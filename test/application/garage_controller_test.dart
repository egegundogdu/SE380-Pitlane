import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/data/remote/remote_repository.dart';
import 'package:garaj/core/domain/domain.dart';

import '../support/controller_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'confirmed preview data and drafts survive sign-out and reinitialization',
    () async {
      final h = Harness();
      addTearDown(h.close);
      await h.controller.initialize(
        accountA,
        preview: true,
        listenConnectivity: false,
      );
      await h.controller.saveVehicle(car(accountA), initialKm: 80000);
      await h.controller.saveFuel(fuel());
      await h.controller.saveDraft('fuel:car', {
        'amount': '2.000,00',
        'note': 'Yarım form',
      });
      expect(h.state.ledger.single.amountKurus, 200000);
      expect(h.state.serviceRecords, isEmpty);
      await h.controller.signOut();
      await h.controller.initialize(
        accountA,
        preview: true,
        listenConnectivity: false,
      );
      expect(h.state.vehicles.single.id, 'car');
      expect(h.state.fuelEntries.single.id, 'fuel');
      expect(h.state.currentKm, 80000);
      expect(h.controller.readDraft('fuel:car')!['note'], 'Yarım form');
    },
  );

  test('turning reminders on in the preview asks for permission', () async {
    final h = Harness();
    addTearDown(h.close);
    await h.controller.initialize(
      accountA,
      preview: true,
      listenConnectivity: false,
    );
    await pumpEventQueue();
    h.notifications.calls.clear();
    await h.controller.saveVehicle(
      car(accountA).copyWith(remindersEnabled: true),
      initialKm: 80000,
    );
    await pumpEventQueue();
    expect(h.notifications.calls.first, 'permission');
    expect(h.notifications.calls, contains('schedule:1'));
  });

  test('a preview launch plans reminders from the phone cache', () async {
    final h = Harness();
    addTearDown(h.close);
    await h.controller.initialize(
      accountA,
      preview: true,
      listenConnectivity: false,
    );
    await h.controller.saveVehicle(car(accountA), initialKm: 80000);
    await h.controller.signOut();
    await pumpEventQueue();
    h.notifications.calls.clear();
    await h.controller.initialize(
      accountA,
      preview: true,
      listenConnectivity: false,
    );
    await pumpEventQueue();
    // Without an account in the cloud the phone's own records are the plan.
    expect(h.notifications.calls, ['cancel', 'schedule:1']);
  });

  test('an offline launch re-plans reminders from the account cache', () async {
    final h = Harness();
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    await pumpEventQueue();
    expect(h.state.vehicles, hasLength(1));
    await h.controller.signOut();
    await pumpEventQueue();
    h.notifications.calls.clear();

    h.remote.failSnapshot = true;
    await h.controller.initialize(accountA, listenConnectivity: false);
    await pumpEventQueue();

    expect(h.state.offline, isTrue);
    expect(h.state.vehicles, hasLength(1), reason: 'the cache shows the car');
    // Launch clears the previous plan, then rebuilds it from the cache
    // instead of leaving the car without reminders until a refresh works.
    expect(h.notifications.calls, ['cancel', 'schedule:1']);
  });

  test(
    'closing a lost session forgets the account but keeps its cache',
    () async {
      final h = Harness();
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      await h.controller.saveDraft('fuel:car', {'amount': '1.000,00'});
      await h.controller.closeAccount();
      expect(h.state.userId, isEmpty);
      expect(h.state.vehicles, isEmpty);
      expect(h.controller.readDraft('fuel:car'), isNull);
      h.remote.failSnapshot = true;
      await h.controller.initialize(accountA, listenConnectivity: false);
      expect(h.state.vehicles, hasLength(1));
      expect(h.controller.readDraft('fuel:car')!['amount'], '1.000,00');
    },
  );

  test('each account restores only its own cache and drafts', () async {
    final h = Harness();
    addTearDown(h.close);
    await h.controller.initialize(
      accountA,
      preview: true,
      listenConnectivity: false,
    );
    await h.controller.saveVehicle(car(accountA), initialKm: 80000);
    await h.controller.saveDraft('fuel', {'owner': 'A'});
    await h.controller.signOut();
    await h.controller.initialize(
      accountB,
      preview: true,
      listenConnectivity: false,
    );
    expect(h.state.vehicles, isEmpty);
    expect(h.controller.readDraft('fuel'), isNull);
    await h.controller.saveDraft('fuel', {'owner': 'B'});
    await h.controller.signOut();
    await h.controller.initialize(
      accountA,
      preview: true,
      listenConnectivity: false,
    );
    expect(h.state.vehicles.single.userId, accountA);
    expect(h.controller.readDraft('fuel')!['owner'], 'A');
  });

  test(
    'a lost server response retries the same operation and counts one expense',
    () async {
      final remote = FakeRemote()..accounts[accountA] = snapshotOf(accountA);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.loseNextSaveResponse = true;
      await h.controller.saveFuel(fuel());
      expect(h.state.pendingCount, 1);
      expect(h.state.fuelEntries, isEmpty);
      expect(h.state.ledger, isEmpty);
      final operationId = h.state.pendingOperations.single['operationId'];
      expect(remote.accounts[accountA]!['fuel_entries'], hasLength(1));
      await h.controller.retryPending();
      expect(h.state.pendingCount, 0);
      expect(h.state.fuelEntries, hasLength(1));
      expect(h.state.ledger.single.amountKurus, 200000);
      expect(remote.operationIds, [operationId, operationId]);
      await h.controller.retryPending();
      expect(remote.operationIds, hasLength(2));
      expect(remote.accounts[accountA]!['fuel_entries'], hasLength(1));
    },
  );

  test(
    'queued network failure persists its operation ID across a new session',
    () async {
      final remote = FakeRemote()..accounts[accountA] = snapshotOf(accountA);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.failSaves = true;
      await h.controller.saveFuel(fuel());
      final operationId = h.state.pendingOperations.single['operationId'];
      await h.controller.signOut();
      await h.controller.initialize(accountA, listenConnectivity: false);
      expect(h.state.pendingOperations.single['operationId'], operationId);
      expect(h.state.ledger, isEmpty);
      remote.failSaves = false;
      await h.controller.retryPending();
      expect(h.state.pendingCount, 0);
      expect(h.state.ledger, hasLength(1));
      expect(remote.operationIds.toSet(), {operationId});
    },
  );

  test(
    'version conflicts keep confirmed values and wait for a user decision',
    () async {
      final original = fuel(amount: 200000, version: 2);
      final remote = FakeRemote()
        ..accounts[accountA] = snapshotOf(accountA, entry: original);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.conflictNextSave = true;
      await h.controller.saveFuel(original.copyWith(amountKurus: 250000));
      expect(h.state.fuelEntries.single.amountKurus, 200000);
      expect(h.state.fuelEntries.single.version, 2);
      expect(h.state.pendingOperations.single['conflict'], isTrue);
      expect(remote.versions.single, 2);
      await h.controller.retryPending();
      expect(remote.operationIds, hasLength(1));
      await h.controller.discardPending(
        h.state.pendingOperations.single['operationId'] as String,
      );
      expect(h.state.pendingCount, 0);
      expect(h.state.fuelEntries.single.amountKurus, 200000);
    },
  );

  test(
    'conflicting historical km cannot change confirmed data or queue a write',
    () async {
      final h = Harness();
      addTearDown(h.close);
      await h.controller.initialize(
        accountA,
        preview: true,
        listenConnectivity: false,
      );
      await h.controller.saveVehicle(car(accountA), initialKm: 80000);
      await expectLater(
        h.controller.saveFuel(fuel().copyWith(odometerKm: 90000)),
        throwsArgumentError,
      );
      expect(h.state.fuelEntries, isEmpty);
      expect(h.state.currentKm, 80000);
      expect(h.state.pendingCount, 0);
    },
  );

  test(
    'a delayed old-account refresh cannot enter the new account cache',
    () async {
      final delayed = Completer<Map<String, List<dynamic>>>();
      final remote = FakeRemote()
        ..delayedSnapshot = delayed
        ..accounts[accountB] = snapshotOf(accountB, vehicleId: 'car-b');
      final h = Harness(remote: remote);
      addTearDown(h.close);
      final oldInitialize = h.controller.initialize(
        accountA,
        listenConnectivity: false,
      );
      await remote.snapshotStarted.future;
      await h.controller.initialize(accountB, listenConnectivity: false);
      delayed.complete(snapshotOf(accountA, vehicleId: 'car-a'));
      await oldInitialize;
      expect(h.state.userId, accountB);
      expect(h.state.vehicles.single.id, 'car-b');
      expect(
        h.storage[accountB]!['garage']!['vehicles'],
        isNot(
          contains(predicate((dynamic row) => (row as Map)['id'] == 'car-a')),
        ),
      );
    },
  );

  test(
    'old operation replay cannot overwrite a newer confirmed server version',
    () async {
      final remote = FakeRemote()..accounts[accountA] = snapshotOf(accountA);
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.loseNextSaveResponse = true;
      await h.controller.saveFuel(fuel());
      expect(h.state.pendingCount, 1);
      // The first operation committed, but another device edited it before the
      // client received the idempotent version-1 response.
      final serverRow =
          remote.accounts[accountA]!['fuel_entries']!.single as Map;
      serverRow['amount_kurus'] = 300000;
      serverRow['version'] = 2;
      await h.controller.refresh();
      expect(h.state.pendingCount, 0);
      expect(h.state.fuelEntries.single.version, 2);
      expect(h.state.fuelEntries.single.amountKurus, 300000);
      expect(h.state.ledger.single.amountKurus, 300000);
    },
  );

  test(
    'a pending old-account RPC response cannot enter the new account',
    () async {
      final delayed = Completer<Map<String, dynamic>>();
      final remote = FakeRemote()
        ..accounts[accountA] = snapshotOf(accountA)
        ..accounts[accountB] = snapshotOf(accountB, vehicleId: 'car-b')
        ..delayedSaveResponse = delayed;
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      final oldSave = h.controller.saveFuel(fuel());
      await remote.saveStarted.future;
      await h.controller.signOut();
      await h.controller.initialize(accountB, listenConnectivity: false);
      delayed.complete({'version': 1});
      await oldSave;
      expect(h.state.userId, accountB);
      expect(h.state.vehicles.single.id, 'car-b');
      expect(h.state.fuelEntries, isEmpty);
      expect(h.state.pendingCount, 0);
      expect(h.state.ledger, isEmpty);
      expect(h.storage[accountB]!['garage']!['fuel'], isEmpty);
    },
  );

  test('a queued fuel deletion keeps the record until it is sent', () async {
    final remote = FakeRemote()
      ..accounts[accountA] = snapshotOf(accountA, entry: fuel());
    final h = Harness(remote: remote);
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    remote.failDeletes = true;
    await h.controller.deleteRecord('fuel', 'fuel');
    expect(h.state.pendingCount, 1);
    expect(h.state.fuelEntries, hasLength(1));
    await h.controller.discardPending(
      h.state.pendingOperations.single['operationId'] as String,
    );
    expect(h.state.pendingCount, 0);
    expect(h.state.fuelEntries, hasLength(1));
  });

  test(
    'a conflicted deletion keeps the record until a confirmed deletion',
    () async {
      final remote = FakeRemote()
        ..accounts[accountA] = snapshotOf(accountA, entry: fuel(version: 2));
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.conflictNextDelete = true;
      await h.controller.deleteRecord('fuel', 'fuel');
      expect(h.state.pendingOperations.single['conflict'], isTrue);
      expect(h.state.fuelEntries, hasLength(1));
      await h.controller.discardPending(
        h.state.pendingOperations.single['operationId'] as String,
      );
      expect(h.state.fuelEntries, hasLength(1));
      await h.controller.deleteRecord('fuel', 'fuel');
      expect(h.state.fuelEntries, isEmpty);
    },
  );

  test(
    'confirmed vehicle deletion removes its records and keeps other vehicles',
    () async {
      final rows = snapshotOf(accountA, entry: fuel(id: 'first'));
      rows['vehicles']!.add({
        ...RemoteRepository.vehiclePayload(car(accountA, id: 'other-car')),
        'user_id': accountA,
        'version': 1,
      });
      rows['fuel_entries']!.add({
        ...RemoteRepository.fuelPayload(fuel(id: 'second')),
        'version': 1,
      });
      rows['fuel_entries']!.add({
        ...RemoteRepository.fuelPayload(
          fuel(id: 'other').copyWith(vehicleId: 'other-car'),
        ),
        'version': 1,
      });
      final remote = FakeRemote()..accounts[accountA] = rows;
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      await h.controller.deleteRecord('vehicle', 'car');
      expect(h.state.vehicles.single.id, 'other-car');
      expect(h.state.fuelEntries.single.id, 'other');
    },
  );

  test(
    'a pending fuel creation stays queued through an authoritative refresh',
    () async {
      final remote = FakeRemote()
        ..accounts[accountA] = snapshotOf(
          accountA,
          entry: fuel(id: 'removed-on-server'),
        );
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.failSaves = true;
      await h.controller.saveFuel(fuel(id: 'pending-new'));
      remote.accounts[accountA]!['fuel_entries']!.clear();
      await h.controller.refresh();
      expect(h.state.pendingCount, 1);
      expect(h.state.fuelEntries, isEmpty);
    },
  );

  test('reading conflict retry refreshes the current server version', () async {
    final day = DateTime.now().subtract(const Duration(days: 1));
    final rows = snapshotOf(accountA);
    rows['odometer_readings']!.add({
      'id': 'reading',
      'vehicle_id': 'car',
      'km': 80000,
      'read_on': RemoteRepository.day(day),
      'source': 'manual',
      'version': 2,
    });
    final remote = FakeRemote()..accounts[accountA] = rows;
    final h = Harness(remote: remote);
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    remote.conflictNextSave = true;
    await h.controller.saveReading(h.state.readings.single.copyWith(km: 80010));
    (rows['odometer_readings']!.single as Map)['version'] = 7;
    await h.controller.retryConflict(
      h.state.pendingOperations.single['operationId'] as String,
    );
    expect(remote.versions, [2, 7]);
    expect(h.state.pendingCount, 0);
    expect(h.state.readings.single.version, 8);
    expect(h.state.readings.single.km, 80010);
  });

  test('issue conflict retry refreshes the current server version', () async {
    final rows = snapshotOf(accountA);
    rows['vehicle_issues']!.add({
      'id': 'issue',
      'vehicle_id': 'car',
      'title': 'Akü',
      'severity': 'warning',
      'resolved_at': null,
      'version': 2,
    });
    final remote = FakeRemote()..accounts[accountA] = rows;
    final h = Harness(remote: remote);
    addTearDown(h.close);
    await h.controller.initialize(accountA, listenConnectivity: false);
    remote.conflictNextSave = true;
    await h.controller.saveIssue(
      h.state.issues.single.copyWith(title: 'Yeni açıklama'),
    );
    (rows['vehicle_issues']!.single as Map)['version'] = 7;
    await h.controller.retryConflict(
      h.state.pendingOperations.single['operationId'] as String,
    );
    expect(remote.versions, [2, 7]);
    expect(h.state.pendingCount, 0);
    expect(h.state.issues.single.version, 8);
    expect(h.state.issues.single.title, 'Yeni açıklama');
  });

  test(
    'restored appraisal conflict retry uses the refreshed version',
    () async {
      final report = AppraisalReport(
        id: 'report',
        vehicleId: 'car',
        reportDate: DateTime.utc(2026, 10, 1),
        company: 'Yeni firma',
        filePath: '$accountA/car/report.pdf',
        mimeType: 'application/pdf',
        version: 2,
      );
      final payload = <String, dynamic>{
        'id': report.id,
        'vehicle_id': report.vehicleId,
        'report_date': RemoteRepository.day(report.reportDate),
        'company': report.company,
        'file_path': report.filePath,
        'mime_type': report.mimeType,
        'km': null,
      };
      final rows = snapshotOf(accountA);
      rows['appraisal_reports']!.add({
        ...payload,
        'company': 'Sunucudaki firma',
        'version': 7,
      });
      final remote = FakeRemote()..accounts[accountA] = rows;
      final h = Harness(remote: remote);
      addTearDown(h.close);
      h.storage[accountA] = {
        'garage': {
          'pending': [
            {
              'operationId': 'old-appraisal-operation',
              'rpc': 'save_appraisal',
              'payload': payload,
              'local': report.toJson(),
              'type': 'appraisal',
              'expectedVersion': 2,
              'conflict': true,
              'createdAt': DateTime.now().toIso8601String(),
            },
          ],
        },
      };
      await h.controller.initialize(accountA, listenConnectivity: false);
      await h.controller.retryConflict('old-appraisal-operation');
      expect(remote.versions.single, 7);
      expect(h.state.pendingCount, 0);
      expect(h.state.appraisals.single.version, 8);
      expect(h.state.appraisals.single.company, 'Yeni firma');
    },
  );

  test(
    'delete conflict retry uses the source record refreshed version',
    () async {
      final rows = snapshotOf(accountA, entry: fuel(version: 2));
      final remote = FakeRemote()..accounts[accountA] = rows;
      final h = Harness(remote: remote);
      addTearDown(h.close);
      await h.controller.initialize(accountA, listenConnectivity: false);
      remote.conflictNextDelete = true;
      await h.controller.deleteRecord('fuel', 'fuel');
      (rows['fuel_entries']!.single as Map)['version'] = 7;
      await h.controller.retryConflict(
        h.state.pendingOperations.single['operationId'] as String,
      );
      expect(remote.deleteVersions, [2, 7]);
      expect(h.state.pendingCount, 0);
      expect(h.state.fuelEntries, isEmpty);
    },
  );
}
