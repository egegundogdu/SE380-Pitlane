import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/app/app.dart';
import 'package:garaj/core/application/garage_controller.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:garaj/core/widgets/garaj_widgets.dart';
import 'package:garaj/features/dashboard/presentation/garage_pages.dart';
import 'package:garaj/features/vehicle/presentation/record_forms.dart';
import 'package:garaj/l10n/garaj_strings.dart';

import '../support/ui_harness.dart';

/// The account under an open form can change while the form stays open.
class _SwitchableGarage extends GarageFixture {
  void switchAccount(String userId) => state = state.copyWith(userId: userId);
}

/// A vehicle whose stored photo cannot be downloaded on this device.
class _UnreachablePhotoGarage extends GarageFixture {
  @override
  GarageState build() {
    final base = super.build();
    return base.copyWith(
      vehicles: [
        base.vehicles.single.copyWith(photoPath: 'test-user/car/photo.jpg'),
      ],
    );
  }

  @override
  Future<Uint8List?> vehiclePhotoBytes(Vehicle vehicle) async => null;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('losing the session closes open forms and forgets the account', (
    tester,
  ) async {
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          garageProvider.overrideWith(PreviewGarage.new),
          sessionModeProvider.overrideWith(PreviewMode.new),
          notificationServiceProvider.overrideWithValue(
            RecordingNotifications(),
          ),
        ],
        child: const GarajApp(),
      ),
    );
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(DashboardPage));
    final container = ProviderScope.containerOf(context);
    final vehicle = container.read(garageProvider).vehicles.single;
    unawaited(showVehicleForm(context, vehicle: vehicle));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'Marka'), findsOneWidget);

    // The gate's user goes away, as when a session expires or is revoked.
    container.read(sessionModeProvider.notifier).preview(false);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TextFormField, 'Marka'), findsNothing);
    expect(find.text('Yerel önizlemeyi aç'), findsOneWidget);
    expect(container.read(garageProvider).userId, isEmpty);
    expect(container.read(garageProvider).vehicles, isEmpty);
    expectNoUiException(tester);
  });

  testWidgets('a form opened in one account never saves into another', (
    tester,
  ) async {
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(
      testApp(
        launcher('Masraf formu', (context) => showExpenseForm(context)),
        garage: _SwitchableGarage.new,
      ),
    );
    await tester.tap(find.text('Masraf formu'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Açıklama'),
      'Kordon otoparkı',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Tutar'), '180');
    final container = ProviderScope.containerOf(
      tester.element(find.text('Kaydet')),
    );
    (container.read(garageProvider.notifier) as _SwitchableGarage)
        .switchAccount('someone-else');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(
      find.text(GarajStrings.tr.uiHesapDegistiFormuYenidenAc).hitTestable(),
      findsOneWidget,
    );
    expect(container.read(garageProvider).expenses, isEmpty);
    expectNoUiException(tester);
  });

  testWidgets('a rejected save explains itself beside the save button', (
    tester,
  ) async {
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(testApp(launcher('Yakıt formu', showFuelForm)));
    await tester.tap(find.text('Yakıt formu'));
    await tester.pumpAndSettle();
    // Valid numbers that a rule still refuses: nothing was bought.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Yakıt tutarı'),
      '0',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Miktar'), '0');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    final error = find.text(GarajStrings.tr.uiTutarVeLitreSifirdanBuyukOlmali);
    // Visible at once, without scrolling the long form.
    expect(error.hitTestable(), findsOneWidget);
    expect(
      tester.getRect(error).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('Kaydet')).top),
    );
    expectNoUiException(tester);
  });

  testWidgets('missing required fields are reported at the save button', (
    tester,
  ) async {
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(
      testApp(launcher('Yakıt formu', (context) => showFuelForm(context))),
    );
    await tester.tap(find.text('Yakıt formu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    expect(
      find.text(GarajStrings.tr.uiIsaretliAlanlariKontrolEt).hitTestable(),
      findsOneWidget,
    );
    expectNoUiException(tester);
  });

  testWidgets('a vehicle photo that cannot load falls back to the silhouette', (
    tester,
  ) async {
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(
      testApp(const VehiclePage(), garage: _UnreachablePhotoGarage.new),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CarIllustration), findsOneWidget);
    expectNoUiException(tester);
  });
}
