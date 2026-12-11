import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:garaj/features/notifications/domain/notification_planner.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  late tz.Location location;
  late tz.TZDateTime now;
  late Vehicle vehicle;
  late ServiceRecord service;
  late List<OdometerReading> readings;

  setUp(() {
    tzdata.initializeTimeZones();
    location = tz.getLocation('Europe/Istanbul');
    now = tz.TZDateTime(location, 2026, 10, 23, 12);
    vehicle = Vehicle(
      id: 'vehicle-1',
      userId: 'user-1',
      brand: 'BMW',
      model: '320i',
      year: 2019,
      plate: '35 TEST 19',
      remindersEnabled: true,
      inspectionDue: DateTime.utc(2026, 11, 20),
    );
    service = ServiceRecord(
      id: 'service-1',
      vehicleId: vehicle.id,
      performedOn: DateTime.utc(2026, 1, 10),
      title: 'Periyodik bakım',
      km: 70000,
      resetsInterval: true,
    );
    readings = [
      OdometerReading(
        id: 'reading-1',
        vehicleId: vehicle.id,
        km: 84500,
        readOn: DateTime.utc(2026, 10, 23),
      ),
    ];
  });

  List<PlannedReminder> plan({
    List<Vehicle>? vehicles,
    List<ServiceRecord>? services,
    tz.TZDateTime? instant,
    Map<String, DateTime> anchors = const {},
  }) => NotificationPlanner.build(
    vehicles: vehicles ?? [vehicle],
    services: services ?? [service],
    readings: readings,
    now: instant ?? now,
    kmAnchors: anchors,
  );

  test('off cancels the entire vehicle plan, including policy reminders', () {
    expect(
      plan(vehicles: [vehicle.copyWith(remindersEnabled: false)]),
      isEmpty,
    );
  });

  test('unknown maintenance schedules only known documents', () {
    final result = plan(services: []);
    expect(result, isNotEmpty);
    expect(result.every((row) => row.kind == ReminderKind.inspection), isTrue);
  });

  test('calendar dates use local 09:00 and never schedule in the past', () {
    final result = plan();
    expect(result.every((row) => row.scheduledFor.isAfter(now)), isTrue);
    expect(result.every((row) => row.scheduledFor.hour == 9), isTrue);
    final due = result.singleWhere((row) => row.key.endsWith('inspection/due'));
    expect(due.scheduledFor, tz.TZDateTime(location, 2026, 11, 20, 9));
    final lead = result.singleWhere(
      (row) => row.key.endsWith('inspection/lead'),
    );
    expect(lead.scheduledFor, tz.TZDateTime(location, 2026, 10, 24, 9));
  });

  test('kilometre cycle retains its weekly day after repeated refresh', () {
    final anchors = NotificationPlanner.activeKmAnchors(
      vehicles: [vehicle],
      services: [service],
      readings: readings,
      now: now,
    );
    final first = plan(anchors: anchors)
        .singleWhere((row) => row.repeatsWeekly);
    final later = tz.TZDateTime(location, 2026, 10, 25, 12);
    final repeated = plan(
      instant: later,
      anchors: anchors,
    ).singleWhere((row) => row.repeatsWeekly);
    expect(first.scheduledFor, tz.TZDateTime(location, 2026, 10, 24, 9));
    expect(repeated.scheduledFor, tz.TZDateTime(location, 2026, 10, 31, 9));
    expect(first.id, repeated.id);
    expect(first.scheduledFor.weekday, repeated.scheduledFor.weekday);
  });

  test('new perodic service removes the previous km-cycle anchor', () {
    final old = NotificationPlanner.activeKmAnchors(
      vehicles: [vehicle],
      services: [service],
      readings: readings,
      now: now,
    );
    final updated = service.copyWith(
      id: 'service-2',
      performedOn: DateTime.utc(2026, 10, 23),
      km: 84500,
    );
    expect(
      NotificationPlanner.activeKmAnchors(
        vehicles: [vehicle],
        services: [service, updated],
        readings: readings,
        now: now,
        previous: old,
      ),
      isEmpty,
    );
    expect(
      plan(services: [service, updated]).any((row) => row.repeatsWeekly),
      isFalse,
    );
  });

  test(
    'stable IDs survive input ordering and are positive Android integers',
    () {
      final other = vehicle.copyWith(id: 'vehicle-2');
      final first = plan(vehicles: [vehicle, other]);
      final second = plan(vehicles: [other, vehicle]);
      expect(first.map((row) => row.id), second.map((row) => row.id));
      expect(first.every((row) => row.id > 0 && row.id <= 0x7fffffff), isTrue);
      expect(first.map((row) => row.id).toSet().length, first.length);
    },
  );

  test('calendar clock uses device timezone and stays 09:00 through DST', () {
    location = tz.getLocation('Europe/Berlin');
    now = tz.TZDateTime(location, 2026, 10, 23, 12);
    final result = plan();
    final due = result.singleWhere((row) => row.key.endsWith('inspection/due'));
    expect(due.scheduledFor.hour, 9);
    expect(due.scheduledFor.location.name, 'Europe/Berlin');
    expect(due.scheduledFor.timeZoneOffset, const Duration(hours: 1));
  });

  test('pending queue remains bounded for many vehicles', () {
    final result = plan(
      vehicles: List.generate(
        50,
        (index) => vehicle.copyWith(id: 'vehicle-$index'),
      ),
    );
    expect(result.length, lessThanOrEqualTo(60));
  });
}
