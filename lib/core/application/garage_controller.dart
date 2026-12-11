import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../config/app_config.dart';
import '../data/local/attachment_files.dart';
import '../data/local/local_store.dart';
import '../data/remote/remote_repository.dart';
import '../data/remote/private_media_repository.dart';
import '../domain/domain.dart';
import '../../features/notifications/data/notification_service.dart';
import 'failures.dart';

const _uuid = Uuid();
const previewUserId = String.fromEnvironment(
  'PREVIEW_USER_ID',
  defaultValue: '00000000-0000-4000-8000-000000000001',
);

class SessionMode extends Notifier<bool> {
  @override
  bool build() => false;
  void preview(bool value) => state = value;
}

final sessionModeProvider = NotifierProvider<SessionMode, bool>(
  SessionMode.new,
);
final garageProvider = NotifierProvider<GarageController, GarageState>(
  GarageController.new,
);

/// One OS reminder service for the app; tests replace it with a recorder.
final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(),
);
final localStoreFactoryProvider = Provider<Future<LocalStore> Function(String)>(
  (ref) => openLocalStore,
);
final remoteRepositoryProvider = Provider<RemoteRepository>(
  (ref) => RemoteRepository(Supabase.instance.client),
);

class GarageState {
  const GarageState({
    this.userId = '',
    this.isPreview = false,
    this.vehicles = const [],
    this.activeVehicleId,
    this.readings = const [],
    this.fuelEntries = const [],
    this.serviceRecords = const [],
    this.expenses = const [],
    this.issues = const [],
    this.stations = const [],
    this.appraisals = const [],
    this.loading = false,
    this.syncing = false,
    this.offline = false,
    this.pendingCount = 0,
    this.lastSync,
    this.error,
    this.pendingOperations = const [],
  });
  final String userId;
  final bool isPreview;
  final List<Vehicle> vehicles;
  final String? activeVehicleId;
  final List<OdometerReading> readings;
  final List<FuelEntry> fuelEntries;
  final List<ServiceRecord> serviceRecords;
  final List<Expense> expenses;
  final List<VehicleIssue> issues;
  final List<Station> stations;
  final List<AppraisalReport> appraisals;
  final bool loading, syncing, offline;
  final int pendingCount;
  final DateTime? lastSync;
  final String? error;
  final List<Map<String, dynamic>> pendingOperations;
  Vehicle? get activeVehicle {
    final found = vehicles.where((v) => v.id == activeVehicleId);
    return found.isEmpty
        ? (vehicles.isEmpty ? null : vehicles.first)
        : found.first;
  }

  List<FuelEntry> get vehicleFuelEntries =>
      fuelEntries.where((e) => e.vehicleId == activeVehicle?.id).toList();
  List<ServiceRecord> get vehicleServiceRecords =>
      serviceRecords.where((e) => e.vehicleId == activeVehicle?.id).toList();
  List<Expense> get vehicleExpenses =>
      expenses.where((e) => e.vehicleId == activeVehicle?.id).toList();
  List<VehicleIssue> get vehicleIssues =>
      issues.where((e) => e.vehicleId == activeVehicle?.id).toList();
  List<OdometerReading> get odometerLog => DomainRules.odometerLog(
    manual: readings,
    fuel: fuelEntries,
    services: serviceRecords,
    vehicleId: activeVehicle?.id,
  );
  int get currentKm => DomainRules.currentKm(odometerLog) ?? 0;
  List<LedgerEntry> get ledger => DomainRules.ledger(
    fuel: fuelEntries,
    services: serviceRecords,
    expenses: expenses,
    vehicleId: activeVehicle?.id,
  );
  GarageState copyWith({
    String? userId,
    bool? isPreview,
    List<Vehicle>? vehicles,
    String? activeVehicleId,
    List<OdometerReading>? readings,
    List<FuelEntry>? fuelEntries,
    List<ServiceRecord>? serviceRecords,
    List<Expense>? expenses,
    List<VehicleIssue>? issues,
    List<Station>? stations,
    List<AppraisalReport>? appraisals,
    bool? loading,
    bool? syncing,
    bool? offline,
    int? pendingCount,
    DateTime? lastSync,
    String? error,
    bool clearError = false,
    List<Map<String, dynamic>>? pendingOperations,
  }) => GarageState(
    userId: userId ?? this.userId,
    isPreview: isPreview ?? this.isPreview,
    vehicles: vehicles ?? this.vehicles,
    activeVehicleId: activeVehicleId ?? this.activeVehicleId,
    readings: readings ?? this.readings,
    fuelEntries: fuelEntries ?? this.fuelEntries,
    serviceRecords: serviceRecords ?? this.serviceRecords,
    expenses: expenses ?? this.expenses,
    issues: issues ?? this.issues,
    stations: stations ?? this.stations,
    appraisals: appraisals ?? this.appraisals,
    loading: loading ?? this.loading,
    syncing: syncing ?? this.syncing,
    offline: offline ?? this.offline,
    pendingCount: pendingCount ?? this.pendingCount,
    lastSync: lastSync ?? this.lastSync,
    error: clearError ? null : (error ?? this.error),
    pendingOperations: pendingOperations ?? this.pendingOperations,
  );
}

class GarageController extends Notifier<GarageState> {
  LocalStore? _store;
  final Map<String, dynamic> _drafts = {};
  final Map<String, String> _attachmentCache = {};
  final List<Map<String, dynamic>> _pending = [];
  bool _sending = false;

  /// Set when a save arrives while a pass is running: that pass may already
  /// have walked past the new record, so the queue is walked once more.
  bool _sendAgain = false;

  /// Each refresh's number; an answer to an older one is out of date.
  int _refreshGeneration = 0;

  /// Counts changes confirmed by the server and applied here. A snapshot
  /// requested before the latest of them may not contain it yet.
  int _appliedWrites = 0;
  int _epoch = 0;
  NotificationService get _notifications =>
      ref.read(notificationServiceProvider);
  Future<void> _notificationQueue = Future<void>.value();
  Future<void> _queueNotificationAction(Future<void> Function() action) {
    final next = _notificationQueue.then((_) async {
      try {
        await action();
      } catch (_) {
        // OS notification failure must never roll back committed records.
      }
    });
    _notificationQueue = next;
    return next;
  }

  /// The local preview plans reminders like a signed-in account: its records
  /// live on this phone, so its reminders belong to this phone too.
  Future<void> _scheduleNotifications() {
    final epoch = _epoch;
    if (state.userId.isEmpty) return Future<void>.value();
    final vehicles = state.vehicles, services = state.serviceRecords;
    final readings = DomainRules.odometerLog(
      manual: state.readings,
      fuel: state.fuelEntries,
      services: services,
    );
    return _queueNotificationAction(() async {
      if (epoch != _epoch) return;
      await _notifications.scheduleForVehicles(
        vehicles: vehicles,
        services: services,
        readings: readings,
      );
    });
  }

  StreamSubscription<List<ConnectivityResult>>? _connectivity;
  @override
  GarageState build() {
    ref.onDispose(() {
      _epoch++;
      _connectivity?.cancel();
    });
    return const GarageState();
  }

  RemoteRepository get _remote => ref.read(remoteRepositoryProvider);

  Future<void> initialize(
    String userId, {
    bool preview = false,
    bool listenConnectivity = true,
  }) async {
    if (state.userId == userId && _store != null) return;
    final epoch = ++_epoch;
    unawaited(
      _queueNotificationAction(
        () => _notifications.cancelAll(clearCycleAnchors: false),
      ),
    );
    final previous = _store;
    _store = null;
    await previous?.close();
    await _connectivity?.cancel();
    if (epoch != _epoch) return;
    AppRuntime.userId = userId;
    AppRuntime.preview = preview;
    state = GarageState(userId: userId, isPreview: preview, loading: true);
    final store = await ref.read(localStoreFactoryProvider)(userId);
    if (epoch != _epoch) {
      await store.close();
      return;
    }
    _store = store;
    _drafts.clear();
    _attachmentCache.clear();
    _pending.clear();
    _sending = false;
    _sendAgain = false;
    final saved = await store.read('garage');
    if (epoch != _epoch) return;
    if (saved != null) {
      _restore(saved);
      _drafts.addAll(Map<String, dynamic>.from(saved['drafts'] ?? {}));
      _attachmentCache.addAll(
        Map<String, String>.from(saved['attachmentCache'] ?? {}),
      );
      _pending.addAll(
        (saved['pending'] as List? ?? []).map(
          // A send interrupted by the app closing is not in flight any more.
          (e) => Map<String, dynamic>.from(e as Map)..remove('sending'),
        ),
      );
    }
    final storedDrafts = await store.read('drafts');
    if (epoch != _epoch) return;
    if (storedDrafts != null) {
      _drafts
        ..clear()
        ..addAll(storedDrafts);
    } else if (_drafts.isNotEmpty) {
      // Drafts used to live inside the account snapshot; move them out once,
      // before the next snapshot write leaves them behind.
      await store.write('drafts', _drafts);
      if (epoch != _epoch) return;
    }
    _publishPending();
    state = state.copyWith(loading: false);
    // Launch cancelled the previous plan; the account's own cache is the best
    // known state, so re-plan from it now. An offline launch would otherwise
    // keep no reminders until a refresh succeeds, which re-plans again.
    unawaited(_scheduleNotifications());
    if (!preview) {
      if (listenConnectivity) {
        _connectivity = Connectivity().onConnectivityChanged.listen((results) {
          if (epoch != _epoch) return;
          final offline = results.contains(ConnectivityResult.none);
          state = state.copyWith(offline: offline);
          if (!offline) unawaited(retryPending());
        });
      }
      await refresh();
    }
  }

  void _restore(Map<String, dynamic> saved) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) decode) =>
        (saved[key] as List? ?? [])
            .map((e) => decode(Map<String, dynamic>.from(e as Map)))
            .toList();
    state = state.copyWith(
      vehicles: list('vehicles', Vehicle.fromJson),
      readings: list('readings', OdometerReading.fromJson),
      fuelEntries: list('fuel', FuelEntry.fromJson),
      serviceRecords: list('services', ServiceRecord.fromJson),
      expenses: list('expenses', Expense.fromJson),
      issues: list('issues', VehicleIssue.fromJson),
      stations: list('stations', Station.fromJson),
      appraisals: list('appraisals', AppraisalReport.fromJson),
      activeVehicleId: saved['activeVehicleId'] as String?,
      lastSync: DateTime.tryParse(saved['lastSync'] as String? ?? ''),
    );
  }

  Future<void> _persist() async => _store?.write('garage', {
    'vehicles': state.vehicles.map((e) => e.toJson()).toList(),
    'readings': state.readings.map((e) => e.toJson()).toList(),
    'fuel': state.fuelEntries.map((e) => e.toJson()).toList(),
    'services': state.serviceRecords.map((e) => e.toJson()).toList(),
    'expenses': state.expenses.map((e) => e.toJson()).toList(),
    'issues': state.issues.map((e) => e.toJson()).toList(),
    'stations': state.stations.map((e) => e.toJson()).toList(),
    'appraisals': state.appraisals.map((e) => e.toJson()).toList(),
    'activeVehicleId': state.activeVehicleId,
    'lastSync': state.lastSync?.toIso8601String(),
    'attachmentCache': _attachmentCache,
    'pending': _pending,
  });
  void _publishPending() => state = state.copyWith(
    pendingCount: _pending.length,
    pendingOperations: List.unmodifiable(
      _pending.map((e) => Map<String, dynamic>.unmodifiable(e)),
    ),
  );
  Future<void> selectVehicle(String id) async {
    state = state.copyWith(activeVehicleId: id);
    await _persist();
  }

  Map<String, dynamic>? readDraft(String key) {
    final value = _drafts[key];
    return value is Map ? Map<String, dynamic>.from(value) : null;
  }

  /// Forms save a draft on every keystroke, so drafts live under their own
  /// key: writing them never re-encodes the whole account.
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    _drafts[key] = value;
    await _store?.write('drafts', _drafts);
  }

  Future<void> clearDraft(String key) async {
    _drafts.remove(key);
    await _store?.write('drafts', _drafts);
  }

  Future<void> refresh() async {
    final epoch = _epoch;
    if (state.isPreview) {
      state = state.copyWith(lastSync: DateTime.now(), clearError: true);
      await _persist();
      return;
    }
    final generation = ++_refreshGeneration;
    final writesBefore = _appliedWrites;
    state = state.copyWith(syncing: true, clearError: true);
    try {
      final data = await _remote.snapshot();
      final stations = data['stations']!.map(RemoteRepository.station).toList();
      if (epoch != _epoch) return;
      // An answer to an older request, or one asked for before a change was
      // confirmed here, would put back what is no longer true: a record just
      // saved. The newer refresh, which every confirmed send starts, brings
      // the current data.
      if (generation != _refreshGeneration || writesBefore != _appliedWrites) {
        return;
      }
      state = state.copyWith(
        vehicles: data['vehicles']!.map(RemoteRepository.vehicle).toList(),
        readings: data['odometer_readings']!
            .map(RemoteRepository.reading)
            .toList(),
        fuelEntries: data['fuel_entries']!
            .map((e) => RemoteRepository.fuel(e, stations))
            .toList(),
        serviceRecords: data['service_records']!
            .map((e) => RemoteRepository.service(e, data['service_parts']!))
            .toList(),
        expenses: data['expenses']!.map(RemoteRepository.expense).toList(),
        issues: data['vehicle_issues']!.map(RemoteRepository.issue).toList(),
        stations: stations,
        appraisals: data['appraisal_reports']!
            .map(RemoteRepository.appraisal)
            .toList(),
        loading: false,
        syncing: false,
        offline: false,
        lastSync: DateTime.now(),
        clearError: true,
      );
      await _persist();
      await retryPending();
      unawaited(_scheduleNotifications());
    } catch (error) {
      // A failure of a request already overtaken says nothing about now.
      if (epoch == _epoch && generation == _refreshGeneration) {
        state = state.copyWith(
          loading: false,
          syncing: false,
          offline: error is! PostgrestException,
          error: _message(error),
        );
      }
    }
  }

  String _message(Object error) => userMessage(error);

  Future<void> _submit(
    String type,
    String rpc,
    Map<String, dynamic> payload,
    Map<String, dynamic> local,
    int? expectedVersion, {
    Map<String, String>? attachment,
    Map<String, dynamic>? confirmed,
  }) async {
    final epoch = _epoch;
    if (state.userId.isEmpty) throw StateError('Önce giriş yapmalısınız.');
    final key = _recordKey(type, local);
    final queuedVersion = _queuedVersion(key);
    // The record as it stands before this change, so that taking back an
    // earlier queued change can also take its fields out of this one.
    final before = _queuedLocal(key) ?? confirmed;
    final op = {
      'operationId': _uuid.v4(),
      'rpc': rpc,
      'payload': payload,
      'local': jsonDecode(jsonEncode(local)),
      'type': type,
      'expectedVersion': queuedVersion ?? expectedVersion,
      // Its version rests on an earlier queued change to the same record.
      if (queuedVersion != null) 'chained': true,
      if (before != null) 'base': jsonDecode(jsonEncode(before)),
      'createdAt': DateTime.now().toIso8601String(),
      'conflict': false,
      'attachment': ?attachment,
    };
    if (state.isPreview) {
      _apply(op, (expectedVersion ?? 0) + 1);
      state = state.copyWith(lastSync: DateTime.now(), clearError: true);
      await _persist();
      return;
    }
    _pending.add(op);
    _publishPending();
    await _persist();
    if (epoch == _epoch && !state.offline) await retryPending();
  }

  Future<void> retryPending() async {
    if (state.isPreview || state.userId.isEmpty) return;
    if (_sending) {
      _sendAgain = true;
      return;
    }
    final epoch = _epoch;
    final remote = _remote;
    _sending = true;
    state = state.copyWith(syncing: true);
    try {
      var again = true;
      while (again) {
        _sendAgain = false;
        final pass = await _sendQueued(epoch, remote);
        if (epoch != _epoch) return;
        // The refresh asks for another pass itself; one more walk then sends
        // whatever was queued while this one was running.
        if (pass.sent) await refresh();
        if (epoch != _epoch) return;
        again = _sendAgain && !pass.stopped;
      }
    } finally {
      if (epoch == _epoch) {
        _sending = false;
        state = state.copyWith(syncing: false);
      }
    }
  }

  /// One walk over the queue, in order. It stops at a record that has to
  /// wait for the network or the server; a record that needs the user is set
  /// aside with the reason, so the records queued behind it still go.
  Future<({bool sent, bool stopped})> _sendQueued(
    int epoch,
    RemoteRepository remote,
  ) async {
    var sent = false;
    for (final op in List<Map<String, dynamic>>.from(_pending)) {
      // Removed by the user while an earlier record was being sent.
      if (!_pending.contains(op)) continue;
      if (op['conflict'] == true) continue;
      final createdAt = DateTime.tryParse(op['createdAt'] as String? ?? '');
      if (createdAt != null &&
          DateTime.now().difference(createdAt) > DomainRules.maxQueuedAge) {
        _setAside(
          op,
          const SyncFailure(
            SyncFailureKind.stale,
            'Bu kayıt 80 günden uzun süredir gönderilmeyi bekliyor. Bu sürede '
            'başka bir cihazdan değiştirilmiş ya da silinmiş olabilir; '
            'göndermeden önce kontrol edin.',
          ),
        );
        await _persist();
        continue;
      }
      // While in flight the record can no longer be taken back.
      op['sending'] = true;
      _publishPending();
      try {
        final attachment = op['attachment'];
        if (attachment is Map) {
          final staged = Map<String, String>.from(attachment);
          await ref
              .read(privateMediaProvider)
              .ensureUploaded(
                bucket: staged['bucket']!,
                path: staged['path']!,
                mime: staged['mime']!,
                readBytes: () async {
                  _checkEpoch(epoch);
                  final Uint8List? bytes;
                  try {
                    bytes = await readPrivateAttachment(staged['localPath']!);
                  } catch (_) {
                    // A file the device cannot read will not become readable
                    // by waiting for the network.
                    throw StateError(
                      'Belgenin cihazdaki kopyası okunamadı. Kaydı kaldırıp '
                      'belgeyi yeniden ekleyin.',
                    );
                  }
                  _checkEpoch(epoch);
                  return bytes;
                },
              );
          if (epoch != _epoch) return (sent: sent, stopped: true);
        }
        final payload = Map<String, dynamic>.from(op['payload'] as Map);
        Map<String, dynamic> result = {};
        if (op['type'] == 'delete') {
          await remote.delete(
            payload['sourceType'],
            payload['id'],
            op['operationId'],
            op['expectedVersion'] ?? 1,
          );
        } else {
          result = await remote.save(
            op['rpc'],
            payload,
            op['operationId'],
            op['expectedVersion'],
          );
        }
        if (epoch != _epoch) return (sent: sent, stopped: true);
        sent = true;
        _appliedWrites++;
        _apply(
          op,
          (result['version'] as num?)?.toInt() ??
              ((op['expectedVersion'] as int? ?? 0) + 1),
        );
        _pending.removeWhere((p) => p['operationId'] == op['operationId']);
        _publishPending();
        state = state.copyWith(
          offline: false,
          lastSync: DateTime.now(),
          clearError: true,
        );
        await _persist();
      } catch (error) {
        op.remove('sending');
        if (epoch != _epoch) return (sent: sent, stopped: true);
        final failure = classifySyncError(error);
        if (!failure.needsUser) {
          _publishPending();
          state = state.copyWith(
            offline: failure.kind == SyncFailureKind.offline,
            error: failure.message,
          );
          return (sent: sent, stopped: true);
        }
        _setAside(op, failure);
        state = state.copyWith(offline: false, error: failure.message);
        await _persist();
      }
    }
    return (sent: sent, stopped: false);
  }

  void _setAside(Map<String, dynamic> op, SyncFailure failure) {
    op['conflict'] = true;
    op['reason'] = failure.kind.name;
    op['error'] = failure.message;
    _settleChained(op, failure);
    _publishPending();
  }

  /// Later changes to the same record were queued expecting [blocked] to move
  /// it one version ahead. After a version conflict they rest on the same
  /// stale base, so they wait with it rather than overwrite the other
  /// device's change. If [blocked] was refused or cannot be sent, they expect
  /// the version the server still has.
  void _settleChained(Map<String, dynamic> blocked, SyncFailure failure) {
    final key = _recordKey(blocked['type'], blocked['local'] as Map);
    for (final later in _pending.skip(_pending.indexOf(blocked) + 1)) {
      if (later['chained'] != true || later['conflict'] == true) continue;
      if (_recordKey(later['type'], later['local'] as Map) != key) continue;
      if (failure.holdsChain) {
        later['conflict'] = true;
        later['reason'] = failure.kind.name;
        later['error'] = failure.kind == SyncFailureKind.version
            ? failure.message
            : 'Aynı kayıttaki daha önceki bir değişiklik onay beklediği için '
                  'bu değişiklik de bekliyor.';
      } else {
        final expected = (later['expectedVersion'] as int? ?? 1) - 1;
        later['expectedVersion'] = expected < 1 ? null : expected;
      }
    }
  }

  /// Screens start an edit from [latest], so a save is normally the record's
  /// new state as it stands. [shown] is the version a screen opened on: if a
  /// change was queued for the record since then, the save keeps that change
  /// and applies only what differs from [shown]. A field set back to an
  /// earlier value differs from [shown] too, so it is applied, not lost.
  T _onTopOfQueued<T>(
    String key,
    T edited,
    T? shown,
    Map<String, dynamic> Function(T) encode,
    T Function(Map<String, dynamic>) decode,
  ) {
    if (shown == null) return edited;
    final queued = _queuedLocal(key);
    if (queued == null) return edited;
    Object? plain(Object? value) => jsonDecode(jsonEncode(value));
    final base = plain(encode(shown)) as Map;
    final ours = plain(encode(edited)) as Map;
    final merged = Map<String, dynamic>.from(queued);
    for (final field in ours.keys) {
      if (jsonEncode(ours[field]) != jsonEncode(base[field])) {
        merged[field as String] = ours[field];
      }
    }
    return decode(merged);
  }

  /// The record as the newest queued change to [key] leaves it, if any.
  Map<String, dynamic>? _queuedLocal(String key) {
    final op = _pending.reversed
        .where(
          (op) =>
              op['conflict'] != true &&
              op['type'] != 'delete' &&
              _recordKey(op['type'], op['local'] as Map) == key,
        )
        .firstOrNull;
    if (op == null) return null;
    final local = Map<String, dynamic>.from(op['local'] as Map);
    return op['type'] == 'setup'
        ? Map<String, dynamic>.from(local['vehicle'] as Map)
        : local;
  }

  /// [record] as its newest queued change leaves it, or [record] itself.
  /// Edit forms open on this, so a change made offline is what the user sees
  /// and edits next rather than the confirmed values behind it.
  T latest<T>(T record) {
    final key = switch (record) {
      Vehicle(:final id) => 'vehicle:$id',
      FuelEntry(:final id) => 'fuel:$id',
      ServiceRecord(:final id) => 'service:$id',
      Expense(:final id) => 'expense:$id',
      OdometerReading(:final id) => 'reading:$id',
      VehicleIssue(:final id) => 'issue:$id',
      _ => null,
    };
    final local = key == null ? null : _queuedLocal(key);
    if (local == null) return record;
    try {
      final Object value = switch (record) {
        Vehicle() => Vehicle.fromJson(local),
        FuelEntry() => FuelEntry.fromJson(local),
        ServiceRecord() => ServiceRecord.fromJson(local),
        OdometerReading() => OdometerReading.fromJson(local),
        VehicleIssue() => VehicleIssue.fromJson(local),
        _ => Expense.fromJson(local),
      };
      return value as T;
    } catch (_) {
      return record;
    }
  }

  /// The record an operation changes, as `type:id`.
  static String _recordKey(Object? type, Map<dynamic, dynamic> local) =>
      switch (type) {
        'delete' => '${local['sourceType']}:${local['id']}',
        'setup' => 'vehicle:${(local['vehicle'] as Map?)?['id']}',
        _ => '$type:${local['id']}',
      };

  /// A change still waiting in the queue moves its record one version ahead
  /// before a later change to the same record is sent, so the later change
  /// has to expect that version rather than the one on screen. Changes set
  /// aside for the user are skipped: they are not going to be applied.
  int? _queuedVersion(String key) {
    for (final op in _pending.reversed) {
      if (op['conflict'] == true) continue;
      if (_recordKey(op['type'], op['local'] as Map) != key) continue;
      return (op['expectedVersion'] as int? ?? 0) + 1;
    }
    return null;
  }

  Future<void> discardPending(String operationId) async {
    final op = _pending
        .where((p) => p['operationId'] == operationId)
        .firstOrNull;
    if (op == null) return;
    if (op['sending'] == true) {
      throw StateError('Bu kayıt şu an gönderiliyor; artık kaldırılamaz.');
    }
    _rebaseAfter(op);
    _pending.remove(op);
    _publishPending();
    await _persist();
  }

  /// Later changes to the same record were queued on top of [discarded]:
  /// they expect the version it would have made and carry the fields it
  /// changed. Without it they step back one version, and those fields go
  /// back to their values from before it, unless a later change set its own.
  void _rebaseAfter(Map<String, dynamic> discarded) {
    final key = _recordKey(discarded['type'], discarded['local'] as Map);
    final before = discarded['base'] as Map?;
    final changed = discarded['type'] == 'delete'
        ? const <String, dynamic>{}
        : discarded['local'] as Map;
    String json(Object? value) => jsonEncode(value);
    for (final later in _pending.skip(_pending.indexOf(discarded) + 1)) {
      if (later['chained'] != true) continue;
      if (_recordKey(later['type'], later['local'] as Map) != key) continue;
      if (later['conflict'] != true) {
        final expected = (later['expectedVersion'] as int? ?? 1) - 1;
        later['expectedVersion'] = expected < 1 ? null : expected;
      }
      if (before == null || later['type'] == 'delete') continue;
      final local = Map<String, dynamic>.from(later['local'] as Map);
      var reverted = false;
      for (final field in changed.keys) {
        if (field == 'version') continue;
        if (json(changed[field]) == json(before[field])) continue;
        if (json(local[field]) != json(changed[field])) continue;
        local[field as String] = before[field];
        reverted = true;
      }
      if (!reverted) continue;
      later['local'] = local;
      later['payload'] = _payloadFor(
        later['type'],
        local,
        Map<String, dynamic>.from(later['payload'] as Map),
      );
    }
  }

  /// The wire payload for a queued change rebuilt from its record.
  static Map<String, dynamic> _payloadFor(
    Object? type,
    Map<String, dynamic> local,
    Map<String, dynamic> previous,
  ) => switch (type) {
    'vehicle' => RemoteRepository.vehiclePayload(Vehicle.fromJson(local)),
    'fuel' => {
      ...RemoteRepository.fuelPayload(FuelEntry.fromJson(local)),
      if (previous['station'] != null) 'station': previous['station'],
    },
    'service' => RemoteRepository.servicePayload(ServiceRecord.fromJson(local)),
    'expense' => RemoteRepository.expensePayload(Expense.fromJson(local)),
    'issue' => RemoteRepository.issuePayload(VehicleIssue.fromJson(local)),
    'reading' => RemoteRepository.readingPayload(
      OdometerReading.fromJson(local),
    ),
    _ => previous,
  };

  Future<void> retryConflict(String operationId) async {
    final epoch = _epoch;
    final op = _pending.firstWhere((p) => p['operationId'] == operationId);
    await refresh();
    if (epoch != _epoch || state.offline || state.error != null) return;
    final local = Map<String, dynamic>.from(op['local'] as Map);
    final type = op['type'] == 'delete' ? local['sourceType'] : op['type'];
    final version = _recordVersion(type, local['id']);
    if (op['expectedVersion'] != null && version == null) {
      op['error'] =
          'Kayıt başka bir cihazdan silinmiş. Bekleyen işlemi kaldırın.';
      _publishPending();
      await _persist();
      return;
    }
    op['expectedVersion'] = version;
    op['operationId'] = _uuid.v4();
    op['conflict'] = false;
    // Confirmed by the user against the server's current version: a new
    // operation, no longer resting on an earlier queued one or its age.
    op['createdAt'] = DateTime.now().toIso8601String();
    op.remove('chained');
    op.remove('error');
    op.remove('reason');
    _publishPending();
    await _persist();
    await retryPending();
  }

  List<T> _replace<T>(
    List<T> source,
    T value,
    String id,
    String Function(T) key,
  ) => [...source.where((e) => key(e) != id), value];
  int? _recordVersion(Object? type, Object? id) => switch (type) {
    'vehicle' => state.vehicles.where((e) => e.id == id).firstOrNull?.version,
    'fuel' => state.fuelEntries.where((e) => e.id == id).firstOrNull?.version,
    'service' =>
      state.serviceRecords.where((e) => e.id == id).firstOrNull?.version,
    'expense' => state.expenses.where((e) => e.id == id).firstOrNull?.version,
    'reading' => state.readings.where((e) => e.id == id).firstOrNull?.version,
    'issue' => state.issues.where((e) => e.id == id).firstOrNull?.version,
    'appraisal' =>
      state.appraisals.where((e) => e.id == id).firstOrNull?.version,
    _ => null,
  };

  void _apply(Map<String, dynamic> op, int version) {
    final local = Map<String, dynamic>.from(op['local'] as Map);
    final type = op['type'];
    final id = local['id'];
    final currentVersion = switch (type) {
      'vehicle' => state.vehicles.where((e) => e.id == id).firstOrNull?.version,
      'fuel' => state.fuelEntries.where((e) => e.id == id).firstOrNull?.version,
      'service' =>
        state.serviceRecords.where((e) => e.id == id).firstOrNull?.version,
      'expense' => state.expenses.where((e) => e.id == id).firstOrNull?.version,
      'reading' => state.readings.where((e) => e.id == id).firstOrNull?.version,
      'issue' => state.issues.where((e) => e.id == id).firstOrNull?.version,
      'appraisal' =>
        state.appraisals.where((e) => e.id == id).firstOrNull?.version,
      _ => null,
    };
    if (currentVersion != null && currentVersion >= version) return;
    if (type == 'setup') {
      final vehicle = Vehicle.fromJson(
        Map<String, dynamic>.from(local['vehicle'] as Map),
      );
      final reading = OdometerReading.fromJson(
        Map<String, dynamic>.from(local['reading'] as Map),
      );
      state = state.copyWith(
        vehicles: _replace(state.vehicles, vehicle, vehicle.id, (e) => e.id),
        readings: _replace(state.readings, reading, reading.id, (e) => e.id),
        activeVehicleId: vehicle.id,
      );
      if (local['service'] != null) {
        final service = ServiceRecord.fromJson(
          Map<String, dynamic>.from(local['service'] as Map),
        );
        state = state.copyWith(
          serviceRecords: _replace(
            state.serviceRecords,
            service,
            service.id,
            (e) => e.id,
          ),
        );
      }
    } else if (type == 'vehicle') {
      final value = Vehicle.fromJson({...local, 'version': version});
      state = state.copyWith(
        vehicles: _replace(state.vehicles, value, value.id, (e) => e.id),
      );
    } else if (type == 'fuel') {
      final value = FuelEntry.fromJson({...local, 'version': version});
      final stationData = op['station'];
      if (stationData is Map) {
        final station = Station.fromJson(
          Map<String, dynamic>.from(stationData),
        );
        state = state.copyWith(
          stations: _replace(state.stations, station, station.id, (e) => e.id),
        );
      }
      state = state.copyWith(
        fuelEntries: _replace(state.fuelEntries, value, value.id, (e) => e.id),
      );
    } else if (type == 'service') {
      final value = ServiceRecord.fromJson({...local, 'version': version});
      state = state.copyWith(
        serviceRecords: _replace(
          state.serviceRecords,
          value,
          value.id,
          (e) => e.id,
        ),
      );
    } else if (type == 'expense') {
      final value = Expense.fromJson({...local, 'version': version});
      state = state.copyWith(
        expenses: _replace(state.expenses, value, value.id, (e) => e.id),
      );
    } else if (type == 'reading') {
      final value = OdometerReading.fromJson({...local, 'version': version});
      state = state.copyWith(
        readings: _replace(state.readings, value, value.id, (e) => e.id),
      );
    } else if (type == 'issue') {
      final value = VehicleIssue.fromJson({...local, 'version': version});
      state = state.copyWith(
        issues: _replace(state.issues, value, value.id, (e) => e.id),
      );
    } else if (type == 'appraisal') {
      final value = AppraisalReport.fromJson({...local, 'version': version});
      state = state.copyWith(
        appraisals: _replace(state.appraisals, value, value.id, (e) => e.id),
      );
    } else if (type == 'delete') {
      _removeLocal(local['sourceType'], local['id']);
    }
    unawaited(_scheduleNotifications());
  }

  void _checkKm(String vehicleId, int? km, DateTime date, {String? sourceId}) {
    final today = DateTime.now();
    if (dateOnly(date).isAfter(dateOnly(today))) {
      throw ArgumentError('Gelecek tarihli kayıt eklenemez.');
    }
    if (km == null) return;
    if (km < 0) throw ArgumentError('Kilometre negatif olamaz.');
    if (km > DomainRules.maxOdometerKm) {
      throw ArgumentError('Kilometre en fazla 10.000.000 olabilir.');
    }
    // Records still in the queue count too: two offline entries that
    // contradict each other would otherwise both be accepted here and the
    // second one refused by the server later.
    final queued = _withQueued();
    final readings = DomainRules.odometerLog(
      manual: queued.readings,
      fuel: queued.fuel,
      services: queued.services,
      vehicleId: vehicleId,
    ).where((e) => e.sourceId != sourceId && e.id != sourceId).toList();
    if (DomainRules.kilometerConflicts(
      candidate: OdometerReading(
        id: sourceId ?? '',
        vehicleId: vehicleId,
        km: km,
        readOn: date,
      ),
      readings: readings,
    ).isNotEmpty) {
      throw ArgumentError(
        'Kilometre diğer tarihli okumalarla çakışıyor. Kaynak kaydı düzeltin veya kilometreyi boş bırakın.',
      );
    }
  }

  /// Confirmed kilometre sources with the queued changes laid over them, for
  /// checks only; screens keep showing confirmed records. Changes set aside
  /// for the user are left out because they are not going to be applied.
  ({
    List<OdometerReading> readings,
    List<FuelEntry> fuel,
    List<ServiceRecord> services,
  })
  _withQueued() {
    final readings = {for (final e in state.readings) e.id: e};
    final fuel = {for (final e in state.fuelEntries) e.id: e};
    final services = {for (final e in state.serviceRecords) e.id: e};
    Map<String, dynamic> map(Object? value) =>
        Map<String, dynamic>.from(value as Map);
    for (final op in _pending) {
      if (op['conflict'] == true) continue;
      try {
        _layQueued(op, map, readings, fuel, services);
      } catch (_) {
        // An entry this version cannot read must not block every km check.
      }
    }
    return (
      readings: readings.values.toList(),
      fuel: fuel.values.toList(),
      services: services.values.toList(),
    );
  }

  void _layQueued(
    Map<String, dynamic> op,
    Map<String, dynamic> Function(Object?) map,
    Map<String, OdometerReading> readings,
    Map<String, FuelEntry> fuel,
    Map<String, ServiceRecord> services,
  ) {
    final local = map(op['local']);
    switch (op['type']) {
      case 'reading':
        final value = OdometerReading.fromJson(local);
        readings[value.id] = value;
      case 'fuel':
        final value = FuelEntry.fromJson(local);
        fuel[value.id] = value;
      case 'service':
        final value = ServiceRecord.fromJson(local);
        services[value.id] = value;
      case 'setup':
        final reading = OdometerReading.fromJson(map(local['reading']));
        readings[reading.id] = reading;
        if (local['service'] is Map) {
          final service = ServiceRecord.fromJson(map(local['service']));
          services[service.id] = service;
        }
      case 'delete':
        final id = local['id'];
        switch (local['sourceType']) {
          case 'reading':
            readings.remove(id);
          case 'fuel':
            fuel.remove(id);
          case 'service':
            services.remove(id);
          case 'vehicle':
            readings.removeWhere((_, e) => e.vehicleId == id);
            fuel.removeWhere((_, e) => e.vehicleId == id);
            services.removeWhere((_, e) => e.vehicleId == id);
        }
    }
  }

  /// [shown] is the version the screen started from, normally [latest] of
  /// the record; the change is what differs from it. Without it, from the
  /// confirmed record.
  Future<void> saveVehicle(
    Vehicle vehicle, {
    int? initialKm,
    DateTime? lastServiceDate,
    int? lastServiceKm,
    Vehicle? shown,
  }) async {
    final epoch = _epoch;
    final existing = state.vehicles
        .where((e) => e.id == vehicle.id)
        .firstOrNull;
    final edited = _onTopOfQueued(
      'vehicle:${vehicle.id}',
      vehicle,
      shown,
      (e) => e.toJson(),
      Vehicle.fromJson,
    );
    final problem = DomainRules.vehicleProblem(edited);
    if (problem != null) throw ArgumentError(problem);
    if (vehicle.remindersEnabled && existing?.remindersEnabled != true) {
      final granted = await _notifications.requestPermission();
      _checkEpoch(epoch);
      if (!granted) {
        throw StateError(
          'Hatırlatıcıyı açmak için telefon ayarlarından bildirim izni verin.',
        );
      }
    }
    if (existing == null) {
      if (initialKm == null || initialKm < 0) {
        throw ArgumentError('Güncel kilometre gerekli.');
      }
      if (initialKm > DomainRules.maxOdometerKm) {
        throw ArgumentError('Kilometre en fazla 10.000.000 olabilir.');
      }
      if (lastServiceKm != null && lastServiceKm > initialKm) {
        throw ArgumentError(
          'Son bakım kilometresi güncel kilometreden büyük olamaz.',
        );
      }
      final reading = OdometerReading(
        id: _uuid.v4(),
        vehicleId: vehicle.id,
        km: initialKm,
        readOn: DateTime.now(),
      );
      final service = lastServiceDate == null
          ? null
          : ServiceRecord(
              id: _uuid.v4(),
              vehicleId: vehicle.id,
              performedOn: lastServiceDate,
              title: 'Son periyodik bakım',
              km: lastServiceKm,
              resetsInterval: true,
            );
      await _submit(
        'setup',
        'setup_vehicle',
        {
          'vehicle': RemoteRepository.vehiclePayload(vehicle),
          'reading': {
            'id': reading.id,
            'km': reading.km,
            'read_on': RemoteRepository.day(reading.readOn),
          },
          if (service != null)
            'service': RemoteRepository.servicePayload(service),
        },
        {
          'vehicle': vehicle.toJson(),
          'reading': reading.toJson(),
          'service': service?.toJson(),
        },
        null,
      );
    } else {
      await _submit(
        'vehicle',
        'save_vehicle',
        RemoteRepository.vehiclePayload(edited),
        edited.toJson(),
        existing.version,
        confirmed: existing.toJson(),
      );
    }
  }

  /// A change to the vehicle made from its newest version, queued changes
  /// included: what switches and dialogs on the vehicle page save.
  Future<void> changeVehicle(
    String vehicleId,
    Vehicle Function(Vehicle current) change,
  ) async {
    final confirmed = state.vehicles.where((e) => e.id == vehicleId).first;
    final current = latest(confirmed);
    await saveVehicle(change(current), shown: current);
  }

  Future<void> saveFuel(
    FuelEntry edited, {
    Station? station,
    FuelEntry? shown,
  }) async {
    final epoch = _epoch;
    final existing = state.fuelEntries
        .where((e) => e.id == edited.id)
        .firstOrNull;
    final fuel = _onTopOfQueued(
      'fuel:${edited.id}',
      edited,
      shown,
      (e) => e.toJson(),
      FuelEntry.fromJson,
    );
    if (fuel.amountKurus <= 0 ||
        fuel.litersMilli <= 0 ||
        fuel.unitPriceKurus <= 0) {
      throw ArgumentError('Tutar, litre ve birim fiyat sıfırdan büyük olmalı.');
    }
    _checkKm(fuel.vehicleId, fuel.odometerKm, fuel.filledAt, sourceId: fuel.id);
    final opCount = _pending.length;
    await _submit(
      'fuel',
      'save_fuel_entry',
      {
        ...RemoteRepository.fuelPayload(fuel),
        if (station != null)
          'station': RemoteRepository.stationPayload(station),
      },
      fuel.toJson(),
      existing?.version,
      confirmed: existing?.toJson(),
    );
    if (epoch == _epoch && station != null) {
      state = state.copyWith(
        stations: _replace(state.stations, station, station.id, (e) => e.id),
      );
      if (_pending.length > opCount) {
        _pending.last['station'] = station.toJson();
      }
      await _persist();
    }
  }

  Future<void> saveService(ServiceRecord edited, {ServiceRecord? shown}) async {
    final existing = state.serviceRecords
        .where((e) => e.id == edited.id)
        .firstOrNull;
    final service = _onTopOfQueued(
      'service:${edited.id}',
      edited,
      shown,
      (e) => e.toJson(),
      ServiceRecord.fromJson,
    );
    _checkKm(
      service.vehicleId,
      service.km,
      service.performedOn,
      sourceId: service.id,
    );
    if (service.totalCostKurus < 0) {
      throw ArgumentError('Tutar negatif olamaz.');
    }
    await _submit(
      'service',
      'save_service_record',
      RemoteRepository.servicePayload(service),
      service.toJson(),
      existing?.version,
      confirmed: existing?.toJson(),
    );
  }

  Future<void> saveExpense(Expense edited, {Expense? shown}) async {
    final existing = state.expenses.where((e) => e.id == edited.id).firstOrNull;
    final expense = _onTopOfQueued(
      'expense:${edited.id}',
      edited,
      shown,
      (e) => e.toJson(),
      Expense.fromJson,
    );
    if (expense.amountKurus <= 0) {
      throw ArgumentError('Tutar sıfırdan büyük olmalı.');
    }
    await _submit(
      'expense',
      'save_expense',
      RemoteRepository.expensePayload(expense),
      expense.toJson(),
      existing?.version,
      confirmed: existing?.toJson(),
    );
  }

  Future<void> saveIssue(VehicleIssue edited, {VehicleIssue? shown}) async {
    final existing = state.issues.where((e) => e.id == edited.id).firstOrNull;
    final issue = _onTopOfQueued(
      'issue:${edited.id}',
      edited,
      shown,
      (e) => e.toJson(),
      VehicleIssue.fromJson,
    );
    await _submit(
      'issue',
      'save_issue',
      RemoteRepository.issuePayload(issue),
      issue.toJson(),
      existing?.version,
      confirmed: existing?.toJson(),
    );
  }

  Future<void> resolveIssue(VehicleIssue issue) =>
      saveIssue(latest(issue).copyWith(resolvedAt: DateTime.now()));
  Future<void> updateKm(int km, {DateTime? readOn}) async {
    final vehicle = state.activeVehicle;
    if (vehicle == null) return;
    final date = readOn ?? DateTime.now();
    _checkKm(vehicle.id, km, date);
    final reading = OdometerReading(
      id: _uuid.v4(),
      vehicleId: vehicle.id,
      km: km,
      readOn: date,
    );
    await _submit(
      'reading',
      'save_odometer_reading',
      RemoteRepository.readingPayload(reading),
      reading.toJson(),
      null,
    );
  }

  Future<void> saveReading(
    OdometerReading edited, {
    OdometerReading? shown,
  }) async {
    final existing = state.readings.where((e) => e.id == edited.id).firstOrNull;
    final reading = _onTopOfQueued(
      'reading:${edited.id}',
      edited,
      shown,
      (e) => e.toJson(),
      OdometerReading.fromJson,
    );
    _checkKm(
      reading.vehicleId,
      reading.km,
      reading.readOn,
      sourceId: reading.id,
    );
    await _submit(
      'reading',
      'save_odometer_reading',
      RemoteRepository.readingPayload(reading),
      reading.toJson(),
      existing?.version ?? reading.version,
      confirmed: existing?.toJson(),
    );
  }

  Future<void> deleteRecord(String sourceType, String id) async {
    final type = sourceType == 'odometer' ? 'reading' : sourceType;
    int version = 1;
    if (type == 'fuel') {
      version = state.fuelEntries.firstWhere((e) => e.id == id).version;
    }
    if (type == 'service') {
      version = state.serviceRecords.firstWhere((e) => e.id == id).version;
    }
    if (type == 'expense') {
      version = state.expenses.firstWhere((e) => e.id == id).version;
    }
    if (type == 'vehicle') {
      version = state.vehicles.firstWhere((e) => e.id == id).version;
    }
    if (type == 'issue') {
      version = state.issues.firstWhere((e) => e.id == id).version;
    }
    if (type == 'reading') {
      version = state.readings.firstWhere((e) => e.id == id).version;
    }
    if (type == 'appraisal') {
      version = state.appraisals.firstWhere((e) => e.id == id).version;
    }
    await _submit(
      'delete',
      'delete_record',
      {'sourceType': type, 'id': id},
      {'sourceType': type, 'id': id},
      version,
    );
  }

  void _removeLocal(String type, String id) {
    if (type == 'vehicle') {
      state = state.copyWith(
        vehicles: state.vehicles.where((e) => e.id != id).toList(),
        readings: state.readings.where((e) => e.vehicleId != id).toList(),
        fuelEntries: state.fuelEntries.where((e) => e.vehicleId != id).toList(),
        serviceRecords: state.serviceRecords
            .where((e) => e.vehicleId != id)
            .toList(),
        expenses: state.expenses.where((e) => e.vehicleId != id).toList(),
        issues: state.issues.where((e) => e.vehicleId != id).toList(),
        appraisals: state.appraisals.where((e) => e.vehicleId != id).toList(),
      );
    }
    if (type == 'fuel') {
      state = state.copyWith(
        fuelEntries: state.fuelEntries.where((e) => e.id != id).toList(),
      );
    }
    if (type == 'service') {
      state = state.copyWith(
        serviceRecords: state.serviceRecords.where((e) => e.id != id).toList(),
      );
    }
    if (type == 'expense') {
      state = state.copyWith(
        expenses: state.expenses.where((e) => e.id != id).toList(),
      );
    }
    if (type == 'issue') {
      state = state.copyWith(
        issues: state.issues.where((e) => e.id != id).toList(),
      );
    }
    if (type == 'reading') {
      state = state.copyWith(
        readings: state.readings.where((e) => e.id != id).toList(),
      );
    }
    if (type == 'appraisal') {
      state = state.copyWith(
        appraisals: state.appraisals.where((e) => e.id != id).toList(),
      );
    }
  }

  Future<void> pickVehiclePhoto() async {
    final epoch = _epoch;
    final uid = state.userId;
    final preview = state.isPreview;
    final vehicle = state.activeVehicle;
    if (vehicle == null) return;
    final photo = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1800,
      imageQuality: 85,
    );
    _checkEpoch(epoch);
    if (photo == null) return;
    final bytes = await photo.readAsBytes();
    _checkEpoch(epoch);
    final id = _uuid.v4();
    final ext = photo.name.toLowerCase().endsWith('.png') ? 'png' : 'jpg';
    final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
    final localPath = await savePrivateAttachment(uid, '$id.$ext', bytes);
    _checkEpoch(epoch);
    final path = preview ? localPath : '$uid/${vehicle.id}/$id.$ext';
    _attachmentCache['vehicle-photos/$path'] = localPath;
    // Only the photo changes; everything else as the newest queued version.
    final updated = latest(vehicle).copyWith(photoPath: path);
    await _submit(
      'vehicle',
      'save_vehicle',
      RemoteRepository.vehiclePayload(updated),
      updated.toJson(),
      vehicle.version,
      confirmed: vehicle.toJson(),
      attachment: preview
          ? null
          : {
              'bucket': 'vehicle-photos',
              'path': path,
              'mime': mime,
              'localPath': localPath,
            },
    );
  }

  Future<String?> vehiclePhotoUrl(Vehicle vehicle) async {
    if (vehicle.photoPath == null) return null;
    if (state.isPreview) return null;
    return Supabase.instance.client.storage
        .from('vehicle-photos')
        .createSignedUrl(vehicle.photoPath!, 120);
  }

  Future<Uint8List?> vehiclePhotoBytes(Vehicle vehicle) async {
    final epoch = _epoch;
    final uid = state.userId;
    if (vehicle.photoPath == null) return null;
    if (!state.vehicles.any(
      (e) => e.id == vehicle.id && e.photoPath == vehicle.photoPath,
    )) {
      return null;
    }
    if (state.isPreview) return readPrivateAttachment(vehicle.photoPath!);
    final key = 'vehicle-photos/${vehicle.photoPath}';
    final local = _attachmentCache[key];
    if (local != null) {
      final bytes = await readPrivateAttachment(local);
      if (epoch != _epoch) return null;
      if (bytes != null) return bytes;
    }
    final bytes = await ref
        .read(privateMediaProvider)
        .download('vehicle-photos', vehicle.photoPath!);
    if (epoch != _epoch) return null;
    final photoHash = sha256
        .convert(utf8.encode(vehicle.photoPath!))
        .toString();
    final path = await savePrivateAttachment(uid, '$photoHash.jpg', bytes);
    if (epoch != _epoch) return null;
    _attachmentCache[key] = path;
    await _persist();
    return bytes;
  }

  void _checkEpoch(int epoch) {
    if (epoch != _epoch) {
      throw StateError(
        'Hesap değişti. İşlemi kendi hesabınızda yeniden başlatın.',
      );
    }
  }

  Future<void> requestAccountDeletion() async {
    final epoch = _epoch;
    final uid = state.userId;
    final store = _store;
    if (!state.isPreview) {
      await Supabase.instance.client.rpc(
        'request_account_deletion',
        params: {'p_operation_id': _uuid.v4()},
      );
    }
    _checkEpoch(epoch);
    await store?.clear();
    _checkEpoch(epoch);
    await store?.close();
    _checkEpoch(epoch);
    _store = null;
    await clearPrivateAccount(uid);
    _checkEpoch(epoch);
    await signOut();
  }

  Future<void> signOut() async {
    final preview = state.isPreview;
    final epoch = await closeAccount();
    if (epoch == _epoch && !preview && AppConfig.configured) {
      await Supabase.instance.client.auth.signOut();
    }
  }

  /// Forgets the open account in memory and closes its store, without
  /// touching the auth session: used when that session has already ended.
  /// The account's local cache, drafts and queue stay for its next sign-in.
  Future<int> closeAccount() async {
    final epoch = ++_epoch;
    final store = _store;
    final connectivity = _connectivity;
    _store = null;
    _connectivity = null;
    _pending.clear();
    _drafts.clear();
    _attachmentCache.clear();
    AppRuntime.userId = '';
    AppRuntime.preview = false;
    state = const GarageState();
    ref.read(sessionModeProvider.notifier).preview(false);
    await _queueNotificationAction(_notifications.cancelAll);
    await connectivity?.cancel();
    await store?.close();
    return epoch;
  }
}
