import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/application/garage_controller.dart';
import 'package:garaj/core/data/remote/remote_repository.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:garaj/features/dashboard/presentation/garage_pages.dart';
import 'package:garaj/features/vehicle/presentation/record_forms.dart';
import 'package:garaj/l10n/garaj_strings.dart';

import '../support/ui_harness.dart';

/// The fixture's fuel entry has a change waiting in the queue.
class QueuedEditGarage extends GarageFixture {
  @override
  T latest<T>(T record) => record is FuelEntry
      ? record.copyWith(amountKurus: 300000, notes: 'Bekleyen not') as T
      : record;
}

/// Two queued changes: one set aside as too old, one on its way.
class PendingGarage extends GarageFixture {
  static final sentAnyway = <String>[];
  @override
  GarageState build() => super.build().copyWith(
    pendingCount: 2,
    pendingOperations: const [
      {
        'operationId': 'old-change',
        'type': 'fuel',
        'local': {'id': 'fuel'},
        'conflict': true,
        'reason': 'stale',
        'error': 'Bu kayıt 80 günden uzun süredir gönderilmeyi bekliyor.',
      },
      {
        'operationId': 'in-flight',
        'type': 'fuel',
        'local': {'id': 'other'},
        'conflict': false,
        'sending': true,
      },
    ],
  );
  @override
  Future<void> retryConflict(String operationId) async =>
      sentAnyway.add(operationId);
}

/// Declarations made at 00:30 on 25 October in Turkey, as the server sends
/// them back: 21:30Z the day before.
class MidnightDeclarationGarage extends GarageFixture {
  @override
  GarageState build() {
    final base = super.build();
    return base.copyWith(
      vehicles: [
        RemoteRepository.vehicle({
          ...RemoteRepository.vehiclePayload(base.vehicles.single),
          'user_id': 'test-user',
          'engine_status': 'normal',
          'engine_status_at': '2026-10-24T21:30:00Z',
          'fuel_level_pct': 40,
          'fuel_level_at': '2026-10-24T21:30:00Z',
        }),
      ],
    );
  }
}

Future<void> open(
  WidgetTester tester,
  void Function(BuildContext) action, {
  Size size = const Size(390, 844),
  GarageController Function() garage = GarageFixture.new,
}) async {
  useSurface(tester, size);
  await tester.pumpWidget(testApp(launcher('Aç', action), garage: garage));
  await tester.tap(find.text('Aç'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the add menu stays below the status bar in landscape', (
    tester,
  ) async {
    tester.view.padding = const FakeViewPadding(top: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 24);
    addTearDown(tester.view.resetPadding);
    addTearDown(tester.view.resetViewPadding);
    await open(tester, showAddMenu, size: const Size(844, 390));
    expect(
      tester.getTopLeft(find.byType(BottomSheet)).dy,
      greaterThanOrEqualTo(24),
    );
    expectNoUiException(tester);
  });

  testWidgets('a note stops at the length the server accepts', (tester) async {
    await open(tester, (c) => showExpenseForm(c));
    final note = find.widgetWithText(TextFormField, 'Not');
    await tester.ensureVisible(note);
    await tester.enterText(note, 'x' * (DomainRules.maxNoteLength + 100));
    expect(
      tester.widget<TextFormField>(note).controller!.text,
      hasLength(DomainRules.maxNoteLength),
    );
  });

  testWidgets('an edit form opens on the queued change and says so', (
    tester,
  ) async {
    await open(
      tester,
      (c) => showFuelForm(
        c,
        entry: ProviderScope.containerOf(c)
            .read(garageProvider)
            .fuelEntries
            .single,
      ),
      garage: QueuedEditGarage.new,
    );
    expect(
      find.text(GarajStrings.tr.uiBekleyenDegisiklikGosteriliyor),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextFormField, '3000,00'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Bekleyen not'), findsOneWidget);
  });

  testWidgets('an old change can be sent anyway; one in flight cannot go', (
    tester,
  ) async {
    PendingGarage.sentAnyway.clear();
    await open(tester, showSettings, garage: PendingGarage.new);
    Future<void> openRow(String subtitle) async {
      final row = find.text(subtitle);
      await tester.scrollUntilVisible(
        row,
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(row);
      await tester.pumpAndSettle();
    }

    await openRow('Bu kayıt 80 günden uzun süredir gönderilmeyi bekliyor.');
    expect(
      find.text(GarajStrings.tr.uiUzunSuredirBekleyenKayit),
      findsOneWidget,
    );
    expect(find.text(GarajStrings.tr.uiBekleyenIslemiKaldir), findsOneWidget);
    await tester.tap(find.text(GarajStrings.tr.uiYineDeGonder));
    await tester.pumpAndSettle();
    expect(PendingGarage.sentAnyway, ['old-change']);

    await openRow(GarajStrings.tr.uiBaglantiKuruldugundaOtomatikGonderilir);
    expect(find.text(GarajStrings.tr.uiKayitSuAnGonderiliyor), findsOneWidget);
    expect(find.text(GarajStrings.tr.uiBekleyenIslemiKaldir), findsNothing);
    expect(find.text(GarajStrings.tr.uiTekrarDene), findsNothing);
    await tester.tap(find.text(GarajStrings.tr.uiKapat));
    await tester.pumpAndSettle();
    expectNoUiException(tester);
  });

  testWidgets('a declaration shows the day it was made in Turkey', (
    tester,
  ) async {
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(
      testApp(const VehiclePage(), garage: MidnightDeclarationGarage.new),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('25 Eki 2026', skipOffstage: false),
      findsNWidgets(2),
    );
    expect(
      find.textContaining('24 Eki 2026', skipOffstage: false),
      findsNothing,
    );
  });
}
