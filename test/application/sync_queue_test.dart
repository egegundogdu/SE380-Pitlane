import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/config/app_config.dart';
import 'package:garaj/core/data/remote/private_media_repository.dart';
import 'package:garaj/core/data/remote/remote_repository.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../support/controller_harness.dart';

/// Enforces optimistic versions on fuel entries, as save_record does.
class VersionedRemote extends FakeRemote {
  /// Operations that reached this server while it was online.
  final reached = <String>[];

  @override
  Future<Map<String, dynamic>> save(
    String rpc,
    Map<String, dynamic> payload,
    String operationId,
    int? version,
  ) async {
    if (!failSaves) reached.add(operationId);
    if (!failSaves && rpc == 'save_fuel_entry') {
      final rows = accounts.putIfAbsent(
        AppRuntime.userId,
        () => snapshotOf(AppRuntime.userId),
      );
      final current = rows['fuel_entries']!
          .cast<Map>()
          .where((row) => row['id'] == payload['id'])
          .firstOrNull?['version'];
      if (current != null &&
          current != version &&
          appliedOperations[operationId] == null) {
        throw const PostgrestException(
          message: 'VERSION_CONFLICT',
          code: '40001',
        );
      }
    }
    return super.save(rpc, payload, operationId, version);
  }
}

/// Storage without the object, so the device copy has to be uploaded.
class AbsentObjectMedia extends PrivateMediaRepository {
  AbsentObjectMedia(super.client);
  @override
  Future<void> ensureUploaded({
    required String bucket,
    required String path,
    required String mime,
    required Future<Uint8List?> Function() readBytes,
  }) async {
    if (await readBytes() == null) {
      throw StateError(
        'Belgenin cihazdaki kopyası bulunamadı. Yeniden ekleyin.',
      );
    }
  }
}

Expense wash(String id) => Expense(
  id: id,
  vehicleId: 'car',
  spentOn: DateTime.now().subtract(const Duration(days: 1)),
  category: 'wash',
  amountKurus: 15000,
  title: 'Yıkama',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a record saved while another send is in flight is sent too', () async {
    final h = Harness();
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    final gate = Completer<Map<String, dynamic>>();
    h.remote.delayedSaveResponse = gate;
    final first = h.controller.saveFuel(fuel(id: 'f1'));
    await h.remote.saveStarted.future;
    await h.controller.saveExpense(wash('e1'));
    gate.complete({'version': 1});
    await first;
    expect(h.state.pendingCount, 0);
    expect(h.remote.operationIds, hasLength(2));
  });

  test(
    'a second offline edit expects the version the first one produces',
    () async {
      final remote = VersionedRemote();
      remote.accounts[accountA] = snapshotOf(accountA, entry: fuel());
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.failSaves = true;
      await h.controller.saveFuel(fuel(amount: 210000));
      await h.controller.saveFuel(fuel(amount: 220000));
      remote.failSaves = false;
      await h.controller.retryPending();
      expect(h.state.pendingOperations, isEmpty);
      expect(remote.versions.skip(remote.versions.length - 2).toList(), [1, 2]);
      expect(h.state.fuelEntries.single.amountKurus, 220000);
      expect(h.state.fuelEntries.single.version, 3);
    },
  );

  test('a form opened before an offline edit keeps that edit', () async {
    final base = fuel();
    final remote = FakeRemote()
      ..accounts[accountA] = snapshotOf(accountA, entry: base);
    final h = Harness(remote: remote);
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    remote.failSaves = true;
    await h.controller.saveFuel(base.copyWith(notes: 'Otoyol öncesi'));
    // This form opened before the note was queued, so it still has none.
    await h.controller.saveFuel(
      base.copyWith(amountKurus: 220000),
      shown: base,
    );
    remote.failSaves = false;
    await h.controller.retryPending();
    final saved = h.state.fuelEntries.single;
    expect(saved.notes, 'Otoyol öncesi');
    expect(saved.amountKurus, 220000);
  });

  for (final fromForm in [true, false]) {
    test('an offline edit can be taken back by editing again'
        '${fromForm ? ' in a form' : ''}', () async {
      final base = fuel();
      final remote = FakeRemote()
        ..accounts[accountA] = snapshotOf(accountA, entry: base);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.failSaves = true;
      await h.controller.saveFuel(base.copyWith(notes: 'Yanlış not'));
      final reopened = h.controller.latest(h.state.fuelEntries.single);
      expect(reopened.notes, 'Yanlış not');
      await h.controller.saveFuel(
        reopened.copyWith(notes: ''),
        shown: fromForm ? reopened : null,
      );
      expect((h.state.pendingOperations.last['local'] as Map)['notes'], '');
      remote.failSaves = false;
      await h.controller.retryPending();
      expect(h.state.pendingOperations, isEmpty);
      expect(h.state.fuelEntries.single.notes, '');
    });
  }

  test('an edit form gets the queued version of a record', () async {
    final base = fuel();
    final remote = FakeRemote()
      ..accounts[accountA] = snapshotOf(accountA, entry: base);
    final h = Harness(remote: remote);
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    final confirmed = h.state.fuelEntries.single;
    expect(identical(h.controller.latest(confirmed), confirmed), isTrue);
    remote.failSaves = true;
    await h.controller.saveFuel(base.copyWith(notes: 'Bekleyen'));
    expect(h.state.fuelEntries.single.notes, '');
    expect(h.controller.latest(confirmed).notes, 'Bekleyen');
  });

  test('an edit behind a refused one goes with the server version', () async {
    final base = fuel();
    final remote = VersionedRemote()
      ..accounts[accountA] = snapshotOf(accountA, entry: base);
    final h = Harness(remote: remote);
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    remote.failSaves = true;
    await h.controller.saveFuel(base.copyWith(notes: 'A'));
    await h.controller.saveFuel(
      h.controller.latest(base).copyWith(amountKurus: 220000),
    );
    remote.failSaves = false;
    remote.failNextSaveWith = const PostgrestException(
      message: 'new row violates check constraint',
      code: '23514',
    );
    await h.controller.retryPending();
    final refused = h.state.pendingOperations.single;
    expect(refused['reason'], 'rejected');
    expect(remote.versions.last, 1);
    expect(h.state.fuelEntries.single.amountKurus, 220000);
  });

  test('a version conflict holds the edits queued behind it', () async {
    final base = fuel();
    final remote = VersionedRemote()
      ..accounts[accountA] = snapshotOf(accountA, entry: base);
    final h = Harness(remote: remote);
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    remote.failSaves = true;
    await h.controller.saveFuel(base.copyWith(notes: 'A'));
    await h.controller.saveFuel(
      h.controller.latest(base).copyWith(amountKurus: 220000),
    );
    // Another device saves the entry before this one reconnects.
    (remote.accounts[accountA]!['fuel_entries']!.single as Map)['version'] = 2;
    remote.failSaves = false;
    await h.controller.retryPending();
    final held = h.state.pendingOperations;
    expect(held, hasLength(2));
    expect(held.every((op) => op['reason'] == 'version'), isTrue);
    // Only the first edit reached the server; the second waits with it.
    expect(remote.reached, hasLength(1));
  });

  test('an offline edit and then delete send consecutive versions', () async {
    final remote = FakeRemote()
      ..accounts[accountA] = snapshotOf(accountA, entry: fuel());
    final h = Harness(remote: remote);
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    remote.failSaves = true;
    remote.failDeletes = true;
    await h.controller.saveFuel(fuel(amount: 210000));
    await h.controller.deleteRecord('fuel', 'fuel');
    remote.failSaves = false;
    remote.failDeletes = false;
    await h.controller.retryPending();
    expect(h.state.pendingOperations, isEmpty);
    expect(remote.deleteVersions.last, 2);
  });

  test(
    'a record whose device copy is lost is set aside; the rest still go',
    () async {
      final remote = FakeRemote();
      final h = Harness(
        remote: remote,
        media: AbsentObjectMedia(remote.client),
      );
      addTearDown(h.close);
      final photoPath =
          '$accountA/car/0f0f0f0f-0f0f-4f0f-8f0f-0f0f0f0f0f0f.jpg';
      h.storage[accountA] = {
        'garage': {
          'pending': [
            {
              'operationId': '10000000-0000-4000-8000-0000000000aa',
              'rpc': 'save_vehicle',
              'payload': {
                ...RemoteRepository.vehiclePayload(car(accountA)),
                'photo_path': photoPath,
              },
              'local': car(accountA).copyWith(photoPath: photoPath).toJson(),
              'type': 'vehicle',
              'expectedVersion': 1,
              'createdAt': DateTime.now().toIso8601String(),
              'conflict': false,
              'attachment': {
                'bucket': 'vehicle-photos',
                'path': photoPath,
                'mime': 'image/jpeg',
                'localPath': 'missing-device-copy/photo.jpg',
              },
            },
          ],
        },
      };
      await h.controller.initialize(accountA, listenConnectivity: false);
      await h.controller.saveExpense(wash('e2'));
      expect(h.state.offline, isFalse);
      final photo = h.state.pendingOperations.single;
      expect(photo['conflict'], isTrue);
      expect(photo['reason'], 'local');
      expect(photo['error'], contains('cihazdaki kopyası bulunamadı'));
      expect(h.remote.operationIds, hasLength(1));
    },
  );

  test('a server refusal is not reported as a change elsewhere', () async {
    final h = Harness();
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    h.remote.failNextSaveWith = const PostgrestException(
      message: 'ODOMETER_CONFLICT',
      code: '23514',
    );
    await h.controller.saveFuel(fuel(id: 'refused'));
    await h.controller.saveExpense(wash('e3'));
    final refused = h.state.pendingOperations.single;
    expect(refused['reason'], 'rejected');
    expect(refused['error'], startsWith('Kilometre, başka tarihli'));
    // The expense queued behind the refused record still reached the server.
    expect(h.remote.operationIds, hasLength(2));
  });

  test('a busy server keeps the record queued without asking', () async {
    final h = Harness();
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    h.remote.failNextSaveWith = const PostgrestException(
      message: 'canceling statement due to statement timeout',
      code: '57014',
    );
    await h.controller.saveFuel(fuel(id: 'later'));
    final queued = h.state.pendingOperations.single;
    expect(queued['conflict'], isFalse);
    expect(h.state.offline, isFalse);
    expect(h.state.error, startsWith('Sunucu şu an yanıt vermiyor'));
    await h.controller.retryPending();
    expect(h.state.pendingOperations, isEmpty);
  });

  test(
    'kilometres still in the queue are checked against each other',
    () async {
      final h = Harness();
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      h.remote.failSaves = true;
      await h.controller.saveFuel(fuel().copyWith(odometerKm: 80000));
      expect(h.state.fuelEntries, isEmpty);
      await expectLater(h.controller.updateKm(70000), throwsArgumentError);
      await h.controller.updateKm(80500);
      expect(h.state.pendingCount, 2);
    },
  );

  test(
    'taking back the first of two offline edits leaves the second to go',
    () async {
      final base = fuel();
      final remote = VersionedRemote()
        ..accounts[accountA] = snapshotOf(accountA, entry: base);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.failSaves = true;
      await h.controller.saveFuel(base.copyWith(notes: 'Geri alınacak'));
      final opened = h.controller.latest(base);
      await h.controller.saveFuel(
        opened.copyWith(amountKurus: 220000),
        shown: opened,
      );
      await h.controller.discardPending(
        h.state.pendingOperations.first['operationId'] as String,
      );
      // What is left rests on the confirmed version, without the note.
      final left = h.state.pendingOperations.single;
      expect(left['expectedVersion'], 1);
      expect((left['local'] as Map)['notes'], '');
      remote.failSaves = false;
      await h.controller.retryPending();
      expect(h.state.pendingOperations, isEmpty);
      final saved = h.state.fuelEntries.single;
      expect(saved.amountKurus, 220000);
      expect(saved.notes, '');
    },
  );

  test(
    'a change being sent stays; one queued behind it can be taken back',
    () async {
      final remote = FakeRemote()..accounts[accountA] = snapshotOf(accountA);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.failSaves = true;
      await h.controller.saveFuel(fuel(id: 'first'));
      await h.controller.saveFuel(fuel(id: 'second'));
      remote.failSaves = false;
      final gate = Completer<Map<String, dynamic>>();
      remote.delayedSaveResponse = gate;
      final sending = h.controller.retryPending();
      await remote.saveStarted.future;
      final [first, second] = h.state.pendingOperations;
      expect(first['sending'], isTrue);
      await expectLater(
        h.controller.discardPending(first['operationId'] as String),
        throwsStateError,
      );
      await h.controller.discardPending(second['operationId'] as String);
      gate.complete({'version': 1});
      await sending;
      expect(h.state.pendingOperations, isEmpty);
      final onServer = remote.accounts[accountA]!['fuel_entries']!.map(
        (row) => (row as Map)['id'],
      );
      expect(onServer, ['first']);
      expect(h.state.fuelEntries.map((e) => e.id), ['first']);
    },
  );

  group('a refresh answered after a newer change', () {
    test('keeps the saved record', () async {
      final remote = FakeRemote()..accounts[accountA] = snapshotOf(accountA);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      final answer = Completer<Map<String, List<dynamic>>>();
      remote.delayedSnapshot = answer;
      final older = h.controller.refresh();
      await remote.snapshotStarted.future;
      await h.controller.saveFuel(fuel());
      expect(h.state.fuelEntries, hasLength(1));
      // Asked for before the save, so it does not have the record.
      answer.complete(snapshotOf(accountA));
      await older;
      expect(h.state.fuelEntries, hasLength(1));
    });

    test('does not report the app offline when it fails', () async {
      final remote = FakeRemote()..accounts[accountA] = snapshotOf(accountA);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      final answer = Completer<Map<String, List<dynamic>>>();
      remote.delayedSnapshot = answer;
      final older = h.controller.refresh();
      await remote.snapshotStarted.future;
      await h.controller.refresh();
      answer.completeError(const SocketException('Timed out long ago'));
      await older;
      expect(h.state.offline, isFalse);
      expect(h.state.error, isNull);
    });
  });

  test(
    'a change older than the queue age limit waits until the user sends it',
    () async {
      final h = Harness();
      addTearDown(h.close);
      final old = fuel(id: 'old');
      final recent = fuel(id: 'recent');
      final edited = old.copyWith(amountKurus: 210000);
      String daysAgo(int days) =>
          DateTime.now().subtract(Duration(days: days)).toIso8601String();
      Map<String, dynamic> queued(
        String operationId,
        FuelEntry entry,
        int days, {
        int? expectedVersion,
      }) => {
        'operationId': operationId,
        'rpc': 'save_fuel_entry',
        'payload': RemoteRepository.fuelPayload(entry),
        'local': entry.toJson(),
        'type': 'fuel',
        'expectedVersion': expectedVersion,
        if (expectedVersion != null) 'chained': true,
        'createdAt': daysAgo(days),
        'conflict': false,
      };
      final maxDays = DomainRules.maxQueuedAge.inDays;
      h.storage[accountA] = {
        'garage': {
          'pending': [
            queued('10000000-0000-4000-8000-0000000000b1', old, maxDays + 1),
            queued('10000000-0000-4000-8000-0000000000b2', recent, maxDays - 1),
            queued(
              '10000000-0000-4000-8000-0000000000b3',
              edited,
              2,
              expectedVersion: 1,
            ),
          ],
        },
      };
      await h.controller.initialize(accountA, listenConnectivity: false);
      // Only the change within the limit went; the old record and the edit
      // queued on top of it wait for the user.
      expect(h.remote.operationIds, ['10000000-0000-4000-8000-0000000000b2']);
      final [head, behind] = h.state.pendingOperations;
      expect(head['reason'], 'stale');
      expect(head['error'], contains('80 günden uzun süredir'));
      expect(behind['reason'], 'stale');
      expect(behind['error'], contains('daha önceki bir değişiklik'));
      // "Yine de gönder" sends each as a new operation on the current data.
      await h.controller.retryConflict(head['operationId'] as String);
      expect(h.remote.operationIds.last, isNot(head['operationId']));
      await h.controller.retryConflict(
        h.state.pendingOperations.single['operationId'] as String,
      );
      expect(h.state.pendingOperations, isEmpty);
      final saved = h.state.fuelEntries.firstWhere((e) => e.id == 'old');
      expect(saved.amountKurus, 210000);
      expect(h.remote.versions.last, 1);
    },
  );
}
