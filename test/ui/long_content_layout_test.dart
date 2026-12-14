import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/application/garage_controller.dart';
import 'package:garaj/core/domain/domain.dart';
import 'package:garaj/features/dashboard/presentation/garage_pages.dart';

import '../support/ui_harness.dart';

/// Very long names and sums near the largest the forms accept.
class LongContentGarage extends GarageFixture {
  @override
  GarageState build() {
    final base = super.build();
    return base.copyWith(
      vehicles: [
        base.vehicles.single.copyWith(
          brand: 'Mercedes-Benz',
          model: 'Sprinter 519 CDI Uzun Şasi Yüksek Tavan Panelvan',
          plate: '34 ABC 1234',
        ),
      ],
      fuelEntries: [
        ...base.fuelEntries,
        FuelEntry(
          id: 'big',
          vehicleId: 'car',
          filledAt: DateTime(2026, 10, 22),
          fuelType: 'benzin',
          litersMilli: 999999,
          unitPriceKurus: 99999,
          amountKurus: 99999999999,
          stationName: 'Petrol Ofisi Kemalpaşa Organize Sanayi Bölgesi Şubesi',
        ),
      ],
    );
  }
}

void main() {
  setUpAll(loadAppFonts);
  const pages = <String, Widget>{
    'dashboard': DashboardPage(),
    'history': HistoryPage(),
    'expenses': ExpensesPage(),
    'vehicle': VehiclePage(),
  };
  for (final size in [const Size(320, 568), const Size(360, 640)]) {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final page in pages.entries) {
        testWidgets('${page.key} fits ${size.width.toInt()} px at x$scale', (
          tester,
        ) async {
          useSurface(tester, size);
          // The long entry falls in the month the expense report opens on.
          await withClock(Clock.fixed(fixtureNow), () async {
            await tester.pumpWidget(
              testApp(page.value, garage: LongContentGarage.new, scale: scale),
            );
            await tester.pumpAndSettle();
          });
          expectNoUiException(tester);
        });
      }
    }
  }
}
