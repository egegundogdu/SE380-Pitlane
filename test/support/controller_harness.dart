// Controller test doubles shared by the application tests: an in-memory
// store, a scriptable remote, and a ProviderContainer harness wired to them.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:garaj/core/application/garage_controller.dart';
import 'package:garaj/core/config/app_config.dart';
import 'package:garaj/core/data/local/local_store.dart';
import 'package:garaj/core/data/remote/private_media_repository.dart';
import 'package:garaj/core/data/remote/remote_repository.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'recording_notifications.dart';

Map<String, dynamic> clone(Map<String, dynamic> value) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);

class MemoryLocalStore implements LocalStore {
  MemoryLocalStore(this.entries);
  final Map<String, Map<String, dynamic>> entries;
  bool closed = false;

  void checkOpen() {
    if (closed) throw StateError('Store is closed');
  }

  @override
  Future<Map<String, dynamic>?> read(String key) async {
    checkOpen();
    return entries[key] == null ? null : clone(entries[key]!);
  }

  @override
  Future<void> write(String key, Map<String, dynamic> value) async {
    checkOpen();
    entries[key] = clone(value);
  }

  @override
  Future<void> remove(String key) async {
    checkOpen();
    entries.remove(key);
  }

  @override
  Future<void> clear() async {
    checkOpen();
    entries.clear();
  }

  @override
  Future<void> close() async {
    closed = true;
  }
}

const accountA = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const accountB = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

Vehicle car(String userId, {String id = 'car'}) => Vehicle(
  id: id,
  userId: userId,
  brand: 'Örnek',
  model: 'Sedan',
  year: 2020,
  plate: '34 ABC 123',
);

FuelEntry fuel({String id = 'fuel', int amount = 200000, int version = 1}) =>
    FuelEntry(
      id: id,
      vehicleId: 'car',
      filledAt: DateTime.now().subtract(const Duration(days: 1)),
      fuelType: 'benzin',
      litersMilli: 40000,
      unitPriceKurus: 5000,
      amountKurus: amount,
      version: version,
    );

Map<String, List<dynamic>> snapshotOf(
  String userId, {
  String vehicleId = 'car',
  FuelEntry? entry,
}) => {
  'vehicles': [
    {
      ...RemoteRepository.vehiclePayload(car(userId, id: vehicleId)),
      'user_id': userId,
      'version': 1,
    },
  ],
  'odometer_readings': <dynamic>[],
  'fuel_entries': [
    if (entry != null)
      {...RemoteRepository.fuelPayload(entry), 'version': entry.version},
  ],
  'service_records': <dynamic>[],
  'service_parts': <dynamic>[],
  'expenses': <dynamic>[],
  'vehicle_issues': <dynamic>[],
  'stations': <dynamic>[],
  'appraisal_reports': <dynamic>[],
};

class FakeRemote extends RemoteRepository {
  FakeRemote()
    : super(
        SupabaseClient(
          'https://garaj-test.invalid',
          'test-only-publishable-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final Map<String, Map<String, List<dynamic>>> accounts = {};
  final Map<String, Map<String, dynamic>> appliedOperations = {};
  final List<String> operationIds = [];
  final List<int?> versions = [];
  bool failSaves = false;
  bool loseNextSaveResponse = false;
  bool conflictNextSave = false;
  bool failDeletes = false;
  bool conflictNextDelete = false;
  final Set<String> appliedDeletes = {};
  final List<int> deleteVersions = [];
  Completer<Map<String, List<dynamic>>>? delayedSnapshot;
  final snapshotStarted = Completer<void>();
  Completer<Map<String, dynamic>>? delayedSaveResponse;
  final saveStarted = Completer<void>();
  bool failSnapshot = false;

  /// Thrown once by the next save, after it is recorded as attempted.
  Object? failNextSaveWith;

  @override
  Future<Map<String, List<dynamic>>> snapshot() async {
    if (failSnapshot) throw const SocketException('Simulated offline launch');
    final uid = AppRuntime.userId;
    final delayed = delayedSnapshot;
    if (delayed != null) {
      delayedSnapshot = null;
      if (!snapshotStarted.isCompleted) snapshotStarted.complete();
      return delayed.future;
    }
    return accounts[uid] ?? snapshotOf(uid);
  }

  @override
  Future<Map<String, dynamic>> save(
    String rpc,
    Map<String, dynamic> payload,
    String operationId,
    int? version,
  ) async {
    final uid = AppRuntime.userId;
    operationIds.add(operationId);
    versions.add(version);
    if (failSaves) throw const SocketException('Simulated offline');
    final failure = failNextSaveWith;
    if (failure != null) {
      failNextSaveWith = null;
      throw failure;
    }
    if (conflictNextSave) {
      conflictNextSave = false;
      throw const PostgrestException(
        message: 'Kayıt başka cihazda güncellendi.',
        code: '40001',
      );
    }
    final existing = appliedOperations[operationId];
    if (existing != null) return existing;
    final result = <String, dynamic>{'version': (version ?? 0) + 1};
    appliedOperations[operationId] = result;
    final rows = accounts.putIfAbsent(uid, () => snapshotOf(uid));
    const saveTables = {
      'save_fuel_entry': 'fuel_entries',
      'save_odometer_reading': 'odometer_readings',
      'save_issue': 'vehicle_issues',
      'save_appraisal': 'appraisal_reports',
    };
    final table = saveTables[rpc];
    if (table != null) {
      rows[table]!.removeWhere(
        (dynamic row) => (row as Map)['id'] == payload['id'],
      );
      rows[table]!.add({...payload, 'version': result['version']});
    }
    if (loseNextSaveResponse) {
      loseNextSaveResponse = false;
      throw const SocketException('Response lost after commit');
    }
    final delayed = delayedSaveResponse;
    if (delayed != null) {
      delayedSaveResponse = null;
      if (!saveStarted.isCompleted) saveStarted.complete();
      return delayed.future;
    }
    return result;
  }

  @override
  Future<void> delete(
    String sourceType,
    String id,
    String operationId,
    int version,
  ) async {
    deleteVersions.add(version);
    if (failDeletes) throw const SocketException('Simulated offline deletion');
    if (conflictNextDelete) {
      conflictNextDelete = false;
      throw const PostgrestException(
        message: 'Silinecek kayıt başka cihazda değişti.',
        code: '40001',
      );
    }
    if (!appliedDeletes.add(operationId)) return;
    final rows = accounts[AppRuntime.userId]!;
    const deleteTables = {
      'fuel': 'fuel_entries',
      'reading': 'odometer_readings',
      'issue': 'vehicle_issues',
      'appraisal': 'appraisal_reports',
      'service': 'service_records',
      'expense': 'expenses',
    };
    final table = deleteTables[sourceType];
    if (table != null) {
      rows[table]!.removeWhere((dynamic row) => (row as Map)['id'] == id);
    }
    if (sourceType == 'vehicle') {
      rows['vehicles']!.removeWhere((dynamic row) => (row as Map)['id'] == id);
      for (final table in [
        'fuel_entries',
        'odometer_readings',
        'service_records',
        'expenses',
        'vehicle_issues',
        'appraisal_reports',
      ]) {
        rows[table]!.removeWhere(
          (dynamic row) => (row as Map)['vehicle_id'] == id,
        );
      }
    }
  }
}

class Harness {
  Harness({FakeRemote? remote, PrivateMediaRepository? media})
    : remote = remote ?? FakeRemote() {
    container = ProviderContainer(
      overrides: [
        localStoreFactoryProvider.overrideWithValue(
          (uid) async => MemoryLocalStore(storage.putIfAbsent(uid, () => {})),
        ),
        remoteRepositoryProvider.overrideWithValue(this.remote),
        if (media != null) privateMediaProvider.overrideWithValue(media),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
    );
  }
  final Map<String, Map<String, Map<String, dynamic>>> storage = {};
  final FakeRemote remote;
  final RecordingNotifications notifications = RecordingNotifications();
  late ProviderContainer container;
  GarageController get controller => container.read(garageProvider.notifier);
  GarageState get state => container.read(garageProvider);
  Future<void> close() async {
    await controller.signOut();
    container.dispose();
    await remote.client.dispose();
  }
}
