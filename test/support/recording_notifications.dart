import 'package:garaj/core/domain/domain.dart';
import 'package:garaj/features/notifications/data/notification_service.dart';

/// Records reminder planning instead of touching the operating system.
class RecordingNotifications implements NotificationService {
  final calls = <String>[];

  @override
  Future<bool> requestPermission() async {
    calls.add('permission');
    return true;
  }

  @override
  Future<void> cancelAll({bool clearCycleAnchors = true}) async =>
      calls.add('cancel');

  @override
  Future<void> scheduleForVehicles({
    required List<Vehicle> vehicles,
    required List<ServiceRecord> services,
    required List<OdometerReading> readings,
  }) async => calls.add('schedule:${vehicles.length}');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
