import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/application/garage_controller.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:garaj/features/dashboard/presentation/garage_pages.dart';
import 'package:garaj/features/vehicle/presentation/record_forms.dart';
import 'package:garaj/l10n/garaj_strings.dart';

import '../support/ui_harness.dart';

void main() {
  setUpAll(loadAppFonts);
  Widget app(Widget child, double scale) => testApp(child, scale: scale);
  for (final layoutSize in [
    const Size(360, 640),
    const Size(390, 844),
    const Size(430, 932),
  ]) {
    for (final scale in [1.0, 2.0]) {
      for (final page in <String, Widget>{
        'dashboard': const DashboardPage(),
        'history': const HistoryPage(),
        'expenses': const ExpensesPage(),
        'vehicle': const VehiclePage(),
      }.entries) {
        testWidgets(
          '${page.key} fits ${layoutSize.width} px at text scale $scale',
          (tester) async {
            tester.view.physicalSize = layoutSize;
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            final previousError = FlutterError.onError!;
            FlutterError.onError = (details) {
              if (details.exceptionAsString().contains('overflowed')) {
                FlutterError.dumpErrorToConsole(details, forceReport: true);
              }
              previousError(details);
            };
            addTearDown(() => FlutterError.onError = previousError);
            await tester.pumpWidget(app(page.value, scale));
            await tester.pumpAndSettle();
            expectNoUiException(tester);
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -1200),
            );
            await tester.pumpAndSettle();
            expectNoUiException(tester);
          },
        );
      }
    }
  }
  for (final layoutSize in [const Size(360, 640), const Size(392, 785)]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('add menu fits ${layoutSize.width} px at text scale $scale', (
        tester,
      ) async {
        tester.view.physicalSize = layoutSize;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          app(
            Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => showAddMenu(context),
                  child: const Text('Menü'),
                ),
              ),
            ),
            scale,
          ),
        );
        await tester.tap(find.text('Menü'));
        await tester.pumpAndSettle();
        expectNoUiException(tester);
        await tester.scrollUntilVisible(
          find.text('Km güncelle'),
          200,
          scrollable: find.byType(Scrollable).last,
        );
        expectNoUiException(tester);
      });
    }
  }
  testWidgets('manual fuel form saves into the same expense ledger', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showFuelForm(context),
                child: const Text('Yakıt formu'),
              ),
            ),
          ),
        ),
        1,
      ),
    );
    await tester.tap(find.text('Yakıt formu'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Yakıt tutarı'),
      '2.086,37',
    );
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Miktar'),
      '40,520',
    );
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Litre fiyatı'),
      '51,49',
    );
    await tester.pump();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'İstasyon / şube'),
      'Test istasyonu',
    );
    await tester.pump();
    debugPrint(
      find
          .byType(TextField)
          .evaluate()
          .map((e) {
            final f = e.widget as TextField;
            return '${f.decoration?.labelText}:${f.controller?.text}';
          })
          .join('|'),
    );
    await tester.scrollUntilVisible(
      find.text('Kaydet'),
      400,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();
    if (find.text('Yakıt formu').evaluate().isEmpty) {
      debugPrint(
        find
            .byType(Text)
            .evaluate()
            .map((e) => (e.widget as Text).data)
            .join('|'),
      );
    }
    expect(find.text('Yakıt formu'), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.text('Yakıt formu')),
    );
    final last = container.read(garageProvider).vehicleFuelEntries.last;
    expect(last.amountKurus, 208637);
    expect(last.litersMilli, 40520);
    expect(
      container
          .read(garageProvider)
          .ledger
          .any((e) => e.sourceId == last.id && e.amountKurus == 208637),
      isTrue,
    );
  });
  group('station of a fuel entry', () {
    Future<void> openFuelForm(
      WidgetTester tester, {
      GarageController Function() garage = GarageFixture.new,
    }) async {
      useSurface(tester, const Size(390, 844));
      await tester.pumpWidget(
        testApp(launcher('Yakıt formu', showFuelForm), garage: garage),
      );
      await tester.tap(find.text('Yakıt formu'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Yakıt tutarı'),
        '1.000,00',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Miktar'),
        '20,5',
      );
      await tester.pump();
    }

    Future<void> typeStation(WidgetTester tester, String name) async {
      final field = find.widgetWithText(TextFormField, 'İstasyon / şube');
      await tester.ensureVisible(field);
      await tester.enterText(field, name);
      await tester.pumpAndSettle();
    }

    GarageState stateOf(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
            .read(garageProvider);

    testWidgets('recent stations are offered and never chosen by themselves', (
      tester,
    ) async {
      await openFuelForm(tester);
      expect(find.text('Shell Karşıyaka'), findsOneWidget);
      expect(find.textContaining('Son yakıt alımı'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsNothing);
      await tester.ensureVisible(find.text('Shell Karşıyaka'));
      await tester.tap(find.text('Shell Karşıyaka'));
      await tester.pump();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expectNoUiException(tester);
    });

    testWidgets('a typed name of a known station is that station', (
      tester,
    ) async {
      await openFuelForm(tester);
      await typeStation(tester, '  shell   KARSIYAKA ');
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      final saved = stateOf(tester).fuelEntries.last;
      expect(saved.amountKurus, 100000);
      expect(saved.stationId, 'station');
      expect(saved.stationName, 'Shell Karşıyaka');
      expectNoUiException(tester);
    });

    testWidgets('branches sharing the typed name wait for the user to pick', (
      tester,
    ) async {
      await openFuelForm(tester, garage: _TwoBranches.new);
      await typeStation(tester, 'opet');
      expect(find.text('Bornova'), findsOneWidget);
      expect(find.text('Alsancak'), findsOneWidget);
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      expect(
        find.text(GarajStrings.tr.uiAyniAdliBirdenFazlaIstasyon),
        findsOneWidget,
      );
      expect(stateOf(tester).fuelEntries, hasLength(1));
      await tester.ensureVisible(find.text('Alsancak'));
      await tester.tap(find.text('Alsancak'));
      await tester.pump();
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();
      final saved = stateOf(tester).fuelEntries.last;
      expect(saved.stationId, 'opet-alsancak');
      expect(saved.stationName, 'Opet');
      expectNoUiException(tester);
    });
  });
}

/// Two branches of one company saved under the same name, as older data may
/// hold them.
class _TwoBranches extends GarageFixture {
  @override
  GarageState build() {
    final base = super.build();
    return base.copyWith(
      stations: [
        ...base.stations,
        const Station(id: 'opet-bornova', name: 'Opet', address: 'Bornova'),
        const Station(id: 'opet-alsancak', name: 'Opet', address: 'Alsancak'),
      ],
    );
  }
}
