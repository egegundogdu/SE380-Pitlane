import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/application/garage_controller.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:garaj/core/theme/garaj_theme.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'recording_notifications.dart';

export 'recording_notifications.dart';

/// The moment the fixture describes. Screens render as of this instant so
/// countdowns, the current month and "x days ago" never drift with the date.
final fixtureNow = DateTime(2026, 10, 24, 12);

class GarageFixture extends GarageController {
  @override
  GarageState build() => GarageState(
    userId: 'test-user',
    activeVehicleId: 'car',
    vehicles: [
      Vehicle(
        id: 'car',
        userId: 'test-user',
        brand: 'BMW',
        model: '320i',
        year: 2019,
        plate: '35 GJ 019',
        engine: '2.0 Turbo',
        color: 'Gri',
      ),
    ],
    readings: [
      OdometerReading(
        id: 'km',
        vehicleId: 'car',
        km: 68450,
        readOn: DateTime(2026, 10, 23),
      ),
    ],
    serviceRecords: [
      ServiceRecord(
        id: 'service',
        vehicleId: 'car',
        performedOn: DateTime(2026, 4, 1),
        title: 'Periyodik bakım',
        km: 65000,
        totalCostKurus: 560000,
        resetsInterval: true,
        parts: const [ServicePart(id: 'part', label: 'Yağ filtresi')],
      ),
    ],
    fuelEntries: [
      FuelEntry(
        id: 'fuel',
        vehicleId: 'car',
        filledAt: DateTime(2026, 10, 20),
        fuelType: 'benzin',
        litersMilli: 40500,
        unitPriceKurus: 5149,
        amountKurus: 208535,
        stationId: 'station',
        stationName: 'Shell Karşıyaka',
      ),
    ],
    stations: const [
      Station(
        id: 'station',
        name: 'Shell Karşıyaka',
        brand: 'Shell',
        taxNo: '1234567890',
        latitude: 38.46,
        longitude: 27.11,
      ),
    ],
  );
  final drafts = <String, Map<String, dynamic>>{};
  @override
  Future<void> refresh() async {}
  @override
  Map<String, dynamic>? readDraft(String key) => drafts[key];
  @override
  Future<void> saveDraft(String key, Map<String, dynamic> value) async {
    drafts[key] = value;
  }

  @override
  Future<void> clearDraft(String key) async {
    drafts.remove(key);
  }

  @override
  Future<void> saveFuel(
    FuelEntry entry, {
    Station? station,
    FuelEntry? shown,
  }) async {
    state = state.copyWith(fuelEntries: [...state.fuelEntries, entry]);
  }
}

class PreviewMode extends SessionMode {
  @override
  bool build() => true;
}

class PreviewGarage extends GarageFixture {
  @override
  GarageState build() =>
      super.build().copyWith(userId: previewUserId, isPreview: true);
}

/// Widget tests render with the bundled fonts, so screens show real glyphs.
Future<void> loadAppFonts() async {
  await initializeDateFormatting('tr_TR');
  await (FontLoader(
    'Inter',
  )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
  await (FontLoader(
    'SpaceGrotesk',
  )..addFont(rootBundle.load('assets/fonts/SpaceGrotesk.ttf'))).load();
  await (FontLoader(
    'Roboto',
  )..addFont(rootBundle.load('assets/fonts/Inter.ttf'))).load();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
}

Widget testApp(
  Widget child, {
  double scale = 1,
  GarageController Function() garage = GarageFixture.new,
  ThemeMode themeMode = ThemeMode.dark,
}) => ProviderScope(
  overrides: [
    garageProvider.overrideWith(garage),
    notificationServiceProvider.overrideWithValue(RecordingNotifications()),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: garajTheme(Brightness.light),
    darkTheme: garajTheme(Brightness.dark),
    themeMode: themeMode,
    locale: const Locale('tr', 'TR'),
    supportedLocales: const [Locale('tr', 'TR')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(body: child),
  ),
);

/// A phone-sized logical surface at device pixel ratio 1.
void useSurface(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

/// Opens [open] from a button, the way the add menu opens record forms.
Widget launcher(String label, void Function(BuildContext context) open) =>
    Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: FilledButton(
            onPressed: () => open(context),
            child: Text(label),
          ),
        ),
      ),
    );

void expectNoUiException(WidgetTester tester) {
  final issue = tester.takeException();
  if (issue != null) {
    debugPrint(issue.toString());
  }
  expect(issue, isNull);
}
