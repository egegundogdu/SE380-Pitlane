import 'package:timezone/timezone.dart' as tz;

import '../../../core/domain/domain.dart';

enum ReminderKind { serviceDate, serviceKm, inspection, insurance, casco }

class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.key,
    required this.vehicleId,
    required this.kind,
    required this.title,
    required this.body,
    required this.scheduledFor,
    this.repeatsWeekly = false,
  });

  final int id;
  final String key;
  final String vehicleId;
  final ReminderKind kind;
  final String title;
  final String body;
  final tz.TZDateTime scheduledFor;
  final bool repeatsWeekly;
}

/// Calendar and kilometre planning without plugins, persistence or Flutter state.
abstract final class NotificationPlanner {
  static String _cycleKey(Vehicle vehicle, ServiceRecord baseline) =>
      '${vehicle.userId}/${vehicle.id}/${baseline.id}/'
      '${baseline.performedOn.toIso8601String()}/${baseline.km}/'
      '${vehicle.serviceIntervalKm}';

  /// Anchors keep the weekly reminder from moving every time the app opens.
  /// Only cycles currently inside the km threshold remain in this map.
  static Map<String, DateTime> activeKmAnchors({
    required List<Vehicle> vehicles,
    required List<ServiceRecord> services,
    required List<OdometerReading> readings,
    required tz.TZDateTime now,
    Map<String, DateTime> previous = const {},
  }) {
    final anchors = <String, DateTime>{};
    for (final vehicle in vehicles) {
      if (!vehicle.remindersEnabled) continue;
      final service = DomainRules.nextService(
        vehicle: vehicle,
        services: services,
        currentKm: DomainRules.currentKm(readings, vehicleId: vehicle.id),
        now: now,
      );
      if (service.baseline == null ||
          service.remainingKm == null ||
          service.remainingKm! > vehicle.remindKmBefore) {
        continue;
      }
      final key = _cycleKey(vehicle, service.baseline!);
      anchors[key] = previous[key] ?? _nextMorning(now);
    }
    return Map.unmodifiable(anchors);
  }

  static List<PlannedReminder> build({
    required List<Vehicle> vehicles,
    required List<ServiceRecord> services,
    required List<OdometerReading> readings,
    required tz.TZDateTime now,
    Map<String, DateTime> kmAnchors = const {},
    int limit = 60,
  }) {
    final result = <PlannedReminder>[];
    final anchors = activeKmAnchors(
      vehicles: vehicles,
      services: services,
      readings: readings,
      now: now,
      previous: kmAnchors,
    );
    void add({
      required Vehicle vehicle,
      required String key,
      required ReminderKind kind,
      required String title,
      required String body,
      required tz.TZDateTime scheduledFor,
      bool weekly = false,
    }) {
      if (!scheduledFor.isAfter(now)) return;
      result.add(
        PlannedReminder(
          id: stableId(key),
          key: key,
          vehicleId: vehicle.id,
          kind: kind,
          title: title,
          body: '${vehicle.plate}: $body',
          scheduledFor: scheduledFor,
          repeatsWeekly: weekly,
        ),
      );
    }

    void calendar({
      required Vehicle vehicle,
      required DateTime? due,
      required String key,
      required ReminderKind kind,
      required String title,
      required int leadDays,
    }) {
      if (due == null) return;
      final dueAt = tz.TZDateTime(
        now.location,
        due.year,
        due.month,
        due.day,
        9,
      );
      if (!dueAt.isAfter(now)) return;
      if (leadDays > 0) {
        var leadAt = tz.TZDateTime(
          now.location,
          due.year,
          due.month,
          due.day - leadDays,
          9,
        );
        if (!leadAt.isAfter(now)) leadAt = _nextMorning(now);
        if (leadAt.isBefore(dueAt)) {
          add(
            vehicle: vehicle,
            key: '$key/lead',
            kind: kind,
            title: '$title yaklaşıyor',
            body: 'Son tarih ${_dateLabel(due)}. Kaydınızı kontrol edin.',
            scheduledFor: leadAt,
          );
        }
      }
      add(
        vehicle: vehicle,
        key: '$key/due',
        kind: kind,
        title: '$title zamanı geldi',
        body: 'Kayıtlı son tarih bugün. Bilgilerinizi güncelleyebilirsiniz.',
        scheduledFor: dueAt,
      );
    }

    for (final vehicle in vehicles) {
      if (!vehicle.remindersEnabled) continue;
      final prefix = '${vehicle.userId}/${vehicle.id}';
      final service = DomainRules.nextService(
        vehicle: vehicle,
        services: services,
        currentKm: DomainRules.currentKm(readings, vehicleId: vehicle.id),
        now: now,
      );
      if (service.hasInformation && service.baseline != null) {
        final cycle = _cycleKey(vehicle, service.baseline!);
        calendar(
          vehicle: vehicle,
          due: service.dueDate,
          key: '$cycle/service-date',
          kind: ReminderKind.serviceDate,
          title: 'Bakım',
          leadDays: vehicle.remindDaysBefore,
        );
        final anchor = anchors[cycle];
        if (anchor != null) {
          final localAnchor = tz.TZDateTime.from(anchor, now.location);
          var next = tz.TZDateTime(
            now.location,
            localAnchor.year,
            localAnchor.month,
            localAnchor.day,
            9,
          );
          while (!next.isAfter(now)) {
            // Calendar weeks preserve 09:00 across daylight-saving changes.
            next = tz.TZDateTime(
              now.location,
              next.year,
              next.month,
              next.day + 7,
              9,
            );
          }
          add(
            vehicle: vehicle,
            key: '$cycle/service-km',
            kind: ReminderKind.serviceKm,
            title: 'Bakım kilometresi yaklaşıyor',
            body:
                'Bakım sınırı ${service.dueKm} km. Bakım yaptıysanız kaydedin.',
            scheduledFor: next,
            weekly: true,
          );
        }
      }
      calendar(
        vehicle: vehicle,
        due: vehicle.inspectionDue,
        key: '$prefix/inspection',
        kind: ReminderKind.inspection,
        title: 'Muayene',
        leadDays: 30,
      );
      calendar(
        vehicle: vehicle,
        due: vehicle.trafficInsuranceDue,
        key: '$prefix/insurance',
        kind: ReminderKind.insurance,
        title: 'Trafik sigortası',
        leadDays: 30,
      );
      calendar(
        vehicle: vehicle,
        due: vehicle.cascoDue,
        key: '$prefix/casco',
        kind: ReminderKind.casco,
        title: 'Kasko',
        leadDays: 30,
      );
    }
    result.sort((a, b) {
      final date = a.scheduledFor.compareTo(b.scheduledFor);
      return date == 0 ? a.key.compareTo(b.key) : date;
    });
    // iOS permits only a bounded pending queue. The app replans at each refresh.
    return List.unmodifiable(result.take(limit < 0 ? 0 : limit));
  }

  /// Stable positive 31-bit IDs, independent of Dart's per-process hashCode.
  static int stableId(String key) {
    var hash = 5381;
    for (final code in key.codeUnits) {
      hash = (hash * 33 + code) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  static tz.TZDateTime _nextMorning(tz.TZDateTime now) {
    final today = tz.TZDateTime(now.location, now.year, now.month, now.day, 9);
    return today.isAfter(now)
        ? today
        : tz.TZDateTime(now.location, now.year, now.month, now.day + 1, 9);
  }

  static String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}.'
      '${date.month.toString().padLeft(2, '0')}.${date.year}';
}
