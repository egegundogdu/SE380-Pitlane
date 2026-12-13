import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:garaj/main.dart' as app;
import 'package:garaj/app/app.dart';
import 'package:garaj/core/application/garage_controller.dart';
import 'package:garaj/core/config/app_config.dart';
import 'package:garaj/core/widgets/garaj_widgets.dart';

const _testUser = '00000000-0000-4000-8000-000000000099';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('local preview: vehicle → fuel → expenses → persisted restore', (
    tester,
  ) async {
    // Fail before launching if the command could touch the normal preview or a
    // configured Supabase account. Only this dedicated local test UID is used.
    expect(
      previewUserId,
      _testUser,
      reason: 'Run with --dart-define=PREVIEW_USER_ID=$_testUser',
    );
    expect(AppConfig.configured, isFalse);
    expect(AppConfig.forcePreview, isFalse);
    await app.main();
    await _waitFor(tester, find.text('Yerel önizlemeyi aç'));
    await tester.tap(find.text('Yerel önizlemeyi aç'));
    await _waitFor(tester, find.byTooltip('Yeni kayıt ekle'));
    final container = ProviderScope.containerOf(
      tester.element(find.byType(GarajApp)),
    );
    final controller = container.read(garageProvider.notifier);
    final existingIds = container
        .read(garageProvider)
        .vehicles
        .map((v) => v.id)
        .toSet();
    String? createdVehicleId;
    try {
      if (container.read(garageProvider).activeVehicle == null) {
        await tester.tap(find.text('İlk aracımı ekle'));
      } else {
        await tester.tap(find.text('Aracım').last);
        await tester.pumpAndSettle();
        await _scrollTo(tester, find.text('Başka bir araç ekle'));
        await tester.tap(find.text('Başka bir araç ekle'));
      }
      await tester.pumpAndSettle();
      await _enter(tester, 'Marka', 'Toyota');
      await _enter(tester, 'Model', 'Corolla');
      await _enter(tester, 'Plaka', '35 TST 99');
      await _enter(tester, 'Güncel kilometre', '80000');
      await _save(tester);
      final vehicle = container.read(garageProvider).activeVehicle!;
      createdVehicleId = vehicle.id;
      expect(existingIds.contains(vehicle.id), isFalse);
      expect(vehicle.brand, 'Toyota');
      expect(container.read(garageProvider).currentKm, 80000);
      await tester.tap(find.byTooltip('Yeni kayıt ekle'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yakıt ekle').last);
      await tester.pumpAndSettle();
      await _enter(tester, 'Yakıt tutarı', '2.086,37');
      await _enter(tester, 'Miktar', '40,520');
      await _enter(tester, 'Litre fiyatı', '51,49');
      // Earlier runs left stations behind; a fresh name never matches them.
      await _enter(
        tester,
        'İstasyon / şube',
        'Test istasyonu ${DateTime.now().millisecondsSinceEpoch}',
      );
      await _save(tester);
      expect(container.read(garageProvider).vehicleFuelEntries, hasLength(1));
      final fuel = container.read(garageProvider).vehicleFuelEntries.single;
      expect(fuel.amountKurus, 208637);
      expect(fuel.litersMilli, 40520);
      await tester.tap(find.text('Masraflar').last);
      await tester.pumpAndSettle();
      expect(find.text(money(208637)), findsWidgets);
      expect(container.read(garageProvider).ledger.single.amountKurus, 208637);
      // A real sign-out closes Drift. The next local sign-in must restore from
      // that account's SQLite file, rather than a retained in-memory provider.
      await controller.signOut();
      await _waitFor(tester, find.text('Yerel önizlemeyi aç'));
      await tester.tap(find.text('Yerel önizlemeyi aç'));
      await _waitFor(tester, find.byTooltip('Yeni kayıt ekle'));
      expect(
        container
            .read(garageProvider)
            .vehicles
            .any((v) => v.id == createdVehicleId),
        isTrue,
      );
      await controller.selectVehicle(createdVehicleId);
      expect(
        container.read(garageProvider).vehicleFuelEntries.single.id,
        fuel.id,
      );
      expect(container.read(garageProvider).ledger.single.amountKurus, 208637);
    } finally {
      // Delete only the vehicle created by this test; retain all older data in
      // the dedicated account and never access the user's normal preview UID.
      if (createdVehicleId != null) {
        if (container.read(garageProvider).userId != _testUser) {
          await controller.initialize(_testUser, preview: true);
        }
        if (container
            .read(garageProvider)
            .vehicles
            .any((v) => v.id == createdVehicleId)) {
          await controller.deleteRecord('vehicle', createdVehicleId);
        }
      }
    }
  });
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 80; i++) {
    await tester.pump(const Duration(milliseconds: 250));
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
  }
  expect(finder, findsWidgets);
}

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isNotEmpty) {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    return;
  }
  final scrollable = find
      .descendant(
        of: find.byType(ListView).last,
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(finder, 350, scrollable: scrollable);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, String label, String value) async {
  final finder = find.widgetWithText(TextFormField, label);
  await _scrollTo(tester, finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, value);
  await tester.pump();
}

Future<void> _save(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await _scrollTo(tester, find.text('Kaydet'));
  await tester.tap(find.text('Kaydet'));
  await tester.pumpAndSettle();
}
