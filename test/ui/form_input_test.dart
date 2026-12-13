import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/application/garage_controller.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:garaj/features/vehicle/presentation/record_forms.dart';

import '../support/ui_harness.dart';

/// Records what the forms hand to the controller instead of saving it.
class RecordingGarage extends GarageFixture {
  static int? initialKm, updatedKm;
  static Vehicle? vehicle;
  static FuelEntry? fuel;
  static void reset() {
    initialKm = updatedKm = null;
    vehicle = null;
    fuel = null;
  }

  @override
  Future<void> saveVehicle(
    Vehicle vehicle, {
    int? initialKm,
    DateTime? lastServiceDate,
    int? lastServiceKm,
    Vehicle? shown,
  }) async {
    RecordingGarage.initialKm = initialKm;
    RecordingGarage.vehicle = vehicle;
  }

  @override
  Future<void> updateKm(int km, {DateTime? readOn}) async => updatedKm = km;

  @override
  Future<void> saveFuel(
    FuelEntry entry, {
    Station? station,
    FuelEntry? shown,
  }) async => fuel = entry;
}

Future<void> openForm(
  WidgetTester tester,
  void Function(BuildContext) open, {
  GarageController Function() garage = RecordingGarage.new,
}) async {
  useSurface(tester, const Size(390, 844));
  await tester.pumpWidget(testApp(launcher('Aç', open), garage: garage));
  await tester.tap(find.text('Aç'));
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String label, String text) async {
  final field = find.widgetWithText(TextFormField, label);
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pump();
}

Future<void> save(WidgetTester tester) async {
  await tester.tap(find.text('Kaydet'));
  await tester.pumpAndSettle();
}

Future<void> fillNewVehicle(WidgetTester tester, {String km = '1000'}) async {
  await enter(tester, 'Marka', 'Fiat');
  await enter(tester, 'Model', 'Egea');
  await enter(tester, 'Plaka', '06 ABC 06');
  await enter(tester, 'Güncel kilometre', km);
}

void main() {
  setUpAll(loadAppFonts);
  setUp(RecordingGarage.reset);

  group('a dot groups thousands', () {
    testWidgets('in the km update form', (tester) async {
      await openForm(tester, showKmForm);
      await enter(tester, 'Gösterge panelindeki kilometre', '80.000');
      await save(tester);
      expect(RecordingGarage.updatedKm, 80000);
    });

    testWidgets('in a new vehicle and its service interval', (tester) async {
      await openForm(tester, showVehicleForm);
      await fillNewVehicle(tester, km: '125.000');
      await enter(tester, 'Bakım aralığı', '15.000');
      await save(tester);
      expect(RecordingGarage.initialKm, 125000);
      expect(RecordingGarage.vehicle?.serviceIntervalKm, 15000);
    });

    testWidgets('in the fuel form kilometre', (tester) async {
      await openForm(tester, (c) => showFuelForm(c));
      await enter(tester, 'Yakıt tutarı', '1.000,00');
      await enter(tester, 'Miktar', '20,5');
      await enter(tester, 'Kilometre (isteğe bağlı)', '68.900');
      await save(tester);
      expect(RecordingGarage.fuel?.odometerKm, 68900);
    });

    testWidgets('and an ambiguous "80.00" is refused, not read as 80', (
      tester,
    ) async {
      await openForm(tester, showKmForm);
      await enter(tester, 'Gösterge panelindeki kilometre', '80.00');
      await save(tester);
      expect(RecordingGarage.updatedKm, isNull);
      expect(find.text('Geçerli bir tam sayı girin'), findsOneWidget);
    });
  });

  group('the server limits are checked in the form', () {
    testWidgets('model year', (tester) async {
      await openForm(tester, showVehicleForm);
      await fillNewVehicle(tester);
      await enter(tester, 'Model yılı', '20025');
      await save(tester);
      expect(RecordingGarage.vehicle, isNull);
      expect(
        find.text('1886 ile ${clock.now().year + 1} arasında olmalı'),
        findsOneWidget,
      );
    });

    testWidgets('service interval in months', (tester) async {
      await openForm(tester, showVehicleForm);
      await fillNewVehicle(tester);
      await enter(tester, 'Zaman aralığı', '0');
      await save(tester);
      expect(RecordingGarage.vehicle, isNull);
      expect(find.text('1 ile 120 arasında olmalı'), findsOneWidget);
    });

    testWidgets('plate length', (tester) async {
      await openForm(tester, showVehicleForm);
      await enter(tester, 'Plaka', 'A' * 40);
      final plate = tester.widget<TextFormField>(
        find.widgetWithText(TextFormField, 'Plaka'),
      );
      expect(plate.controller!.text, hasLength(DomainRules.maxPlateLength));
    });

    testWidgets('a money value with three decimals is flagged at its field', (
      tester,
    ) async {
      await openForm(tester, (c) => showFuelForm(c));
      await enter(tester, 'Yakıt tutarı', '100,555');
      await enter(tester, 'Miktar', '10');
      await save(tester);
      expect(RecordingGarage.fuel, isNull);
      expect(find.text('Geçerli bir sayı girin'), findsOneWidget);
    });
  });

  testWidgets('a rule message reaches the user without a Dart prefix', (
    tester,
  ) async {
    // The fixture keeps the real kilometre rules: 68 450 km on 23.10.2026.
    await openForm(tester, showKmForm, garage: GarageFixture.new);
    await enter(tester, 'Gösterge panelindeki kilometre', '60000');
    await save(tester);
    expect(
      find.text(
        'Kilometre diğer tarihli okumalarla çakışıyor. Kaynak kaydı düzeltin '
        'veya kilometreyi boş bırakın.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Invalid argument'), findsNothing);
  });
}
