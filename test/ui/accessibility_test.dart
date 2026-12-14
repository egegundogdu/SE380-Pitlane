import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garaj/core/theme/garaj_theme.dart';
import 'package:garaj/features/dashboard/presentation/garage_pages.dart';
import 'package:garaj/features/vehicle/presentation/record_forms.dart';

import '../support/ui_harness.dart';

/// Flutter's semantics guidelines: 48 dp Android / 44 pt iOS touch targets
/// and labelled tap targets.
///
/// Text contrast is checked on the colour tokens below instead of with
/// `textContrastGuideline`: that guideline samples the rendered screen at 1×
/// and takes the most frequent light pixel as the text colour. For 9–11 px
/// captions anti-aliased edge pixels outnumber solid ones, so it reported
/// 2.2–4.0:1 for muted text whose actual colour pair is 7.6:1.
Future<void> _meetsGuidelines(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
}

void main() {
  setUpAll(loadAppFonts);
  for (final palette in [GarajPalette.light, GarajPalette.dark]) {
    test(
      'every ${palette.brightness.name} text colour reaches WCAG AA 4.5:1',
      () {
        final surfaces = {
          'canvas': palette.canvas,
          'surface': palette.surface,
          'raised': palette.raised,
        };
        final texts = {
          'ink': palette.ink,
          'muted': palette.inkMuted,
          'accent': palette.accent,
          'ok': palette.ok,
          'warn': palette.warn,
          'danger': palette.danger,
          'info': palette.info,
        };
        final pairs = <String, (Color, Color)>{
          for (final s in surfaces.entries)
            for (final t in texts.entries)
              '${t.key} on ${s.key}': (t.value, s.value),
          // Pills and notices tint the surface with their own colour.
          for (final t in texts.entries)
            '${t.key} pill': (t.value, palette.soft(t.value)),
          for (final t in texts.entries)
            'ink on ${t.key} notice': (palette.ink, palette.soft(t.value)),
          'button label': (palette.onAccent, palette.accent),
          'plate': (PlateColors.ink, PlateColors.body),
        };
        for (final pair in pairs.entries) {
          expect(
            _contrast(pair.value.$1, pair.value.$2),
            greaterThanOrEqualTo(4.5),
            reason: pair.key,
          );
        }
      },
    );
  }
  test('nothing in the type scale is set below 12 px', () {
    final text = garajTheme(Brightness.light).textTheme;
    for (final style in [
      text.displayLarge,
      text.displayMedium,
      text.displaySmall,
      text.headlineLarge,
      text.headlineMedium,
      text.headlineSmall,
      text.titleLarge,
      text.titleMedium,
      text.titleSmall,
      text.bodyLarge,
      text.bodyMedium,
      text.bodySmall,
      text.labelLarge,
      text.labelMedium,
      text.labelSmall,
    ]) {
      expect(style!.fontSize, greaterThanOrEqualTo(12));
    }
  });
  const pages = <String, Widget>{
    'Özet': DashboardPage(),
    'Geçmiş': HistoryPage(),
    'Masraflar': ExpensesPage(),
    'Aracım': VehiclePage(),
  };
  for (final scale in [1.0, 2.0]) {
    for (final page in pages.entries) {
      testWidgets(
        '${page.key} meets tap target and label guidelines at $scale×',
        (tester) async {
          final semantics = tester.ensureSemantics();
          useSurface(tester, const Size(390, 844));
          await tester.pumpWidget(testApp(page.value, scale: scale));
          await tester.pumpAndSettle();
          await _meetsGuidelines(tester);
          // Guidelines judge what is on screen; check the lower half too.
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -700),
          );
          await tester.pumpAndSettle();
          await _meetsGuidelines(tester);
          semantics.dispose();
        },
      );
    }
  }
  testWidgets('add menu meets tap target and label guidelines', (tester) async {
    final semantics = tester.ensureSemantics();
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(testApp(launcher('Menü', showAddMenu)));
    await tester.tap(find.text('Menü'));
    await tester.pumpAndSettle();
    await _meetsGuidelines(tester);
    semantics.dispose();
  });
  testWidgets('fuel form meets tap target and label guidelines', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    useSurface(tester, const Size(390, 844));
    await tester.pumpWidget(testApp(launcher('Yakıt formu', showFuelForm)));
    await tester.tap(find.text('Yakıt formu'));
    await tester.pumpAndSettle();
    await _meetsGuidelines(tester);
    semantics.dispose();
  });
  testWidgets('service meters and charts read their values to screen readers', (
    tester,
  ) async {
    await withClock(Clock.fixed(fixtureNow), () async {
      final semantics = tester.ensureSemantics();
      useSurface(tester, const Size(390, 844));
      await tester.pumpWidget(testApp(const DashboardPage()));
      await tester.pumpAndSettle();
      // Baseline 1 Apr 2026 at 65.000 km: the calendar limit (159 days) comes
      // before the kilometre limit (11.550 km), so it leads.
      expect(
        find.bySemanticsLabel(
          RegExp(
            r'^Bakıma kalan: 159 gün\. 1 Nis 2027 ya da 80\.000 km, '
            r'hangisi önce gelirse\. Durum: Normal\.',
          ),
        ),
        findsOneWidget,
      );
      // The plate is read as part of the vehicle switcher's button label.
      expect(
        find.bySemanticsLabel(
          RegExp(r'Aracı değiştir.*Plaka 35 GJ 019', dotAll: true),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(testApp(const ExpensesPage()));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp(r'^Toplam harcama .*Yakıt')),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'^Son altı dönemin harcamaları: ')),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });
}
