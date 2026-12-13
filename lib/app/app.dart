import '../l10n/garaj_strings.dart';
import '../l10n/app_localizations.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/application/appearance.dart';
import '../core/application/garage_controller.dart';
import '../core/theme/garaj_theme.dart';
import '../features/auth/presentation/session_gate.dart';
import '../features/dashboard/presentation/garage_pages.dart';
import '../features/vehicle/presentation/record_forms.dart';

final _router = GoRouter(
  initialLocation: '/',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) =>
          SessionGate(child: _GarageShell(shell: shell)),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const DashboardPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/history', builder: (_, _) => const HistoryPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/expenses', builder: (_, _) => const ExpensesPage()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/vehicle', builder: (_, _) => const VehiclePage()),
          ],
        ),
      ],
    ),
  ],
);

class GarajApp extends ConsumerWidget {
  const GarajApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: GarajStrings.tr.appName,
    debugShowCheckedModeBanner: false,
    theme: garajTheme(Brightness.light),
    darkTheme: garajTheme(Brightness.dark),
    themeMode: ref.watch(themeModeProvider),
    locale: const Locale('tr', 'TR'),
    supportedLocales: const [Locale('tr', 'TR')],
    localizationsDelegates: [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    routerConfig: _router,
    // Above the navigator, so a lost session closes forms over the tabs too.
    builder: (context, child) => SessionBoundary(
      navigatorKey: _router.routerDelegate.navigatorKey,
      child: child!,
    ),
  );
}

class _GarageShell extends ConsumerWidget {
  const _GarageShell({required this.shell});
  final StatefulNavigationShell shell;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(garageProvider);
    final p = context.palette;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: (p.isDark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark)
          .copyWith(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: p.surface,
            systemNavigationBarIconBrightness: p.isDark
                ? Brightness.light
                : Brightness.dark,
          ),
      child: Scaffold(
        body: Column(
          children: [
            ?_statusStrip(context, state),
            Expanded(child: shell),
          ],
        ),
        bottomNavigationBar: _BottomBar(
          shell: shell,
          onAdd: () => state.activeVehicle == null
              ? showVehicleForm(context)
              : showAddMenu(context),
        ),
      ),
    );
  }

  /// Connection and preview state in one slim strip; it opens Settings.
  Widget? _statusStrip(BuildContext context, GarageState state) {
    if (!(state.isPreview ||
        state.offline ||
        state.pendingCount > 0 ||
        state.syncing)) {
      return null;
    }
    final p = context.palette;
    final lastSync = state.lastSync == null
        ? GarajStrings.tr.uiNotYet
        : '${state.lastSync!.hour.toString().padLeft(2, '0')}:'
              '${state.lastSync!.minute.toString().padLeft(2, '0')}';
    final (icon, text, tone) = state.isPreview
        ? (
            Icons.science_outlined,
            GarajStrings.tr.uiYerelOnizlemeBulutHesabinaBagliDegil,
            Tone.info,
          )
        : state.syncing
        ? (Icons.sync_rounded, GarajStrings.tr.uiEsitleniyor, Tone.info)
        : state.pendingCount > 0
        ? (
            Icons.schedule_rounded,
            GarajStrings.tr.uiKayitGonderilmeyiBekliyor(
              state.pendingCount.toString(),
            ),
            Tone.warn,
          )
        : (
            Icons.cloud_off_outlined,
            GarajStrings.tr.uiCevrimdisiSonEsitleme(lastSync),
            Tone.warn,
          );
    final color = p.tone(tone);
    return Material(
      color: p.soft(color),
      child: SafeArea(
        bottom: false,
        child: InkWell(
          onTap: () => showSettings(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    text,
                    style: context.text.bodySmall?.copyWith(color: p.ink),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, size: 18, color: p.inkMuted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.shell, required this.onAdd});
  final StatefulNavigationShell shell;
  final VoidCallback onAdd;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
          child: Row(
            children: [
              _item(
                context,
                0,
                Icons.space_dashboard_outlined,
                Icons.space_dashboard_rounded,
                GarajStrings.tr.overview,
              ),
              _item(
                context,
                1,
                Icons.history_rounded,
                Icons.history_rounded,
                GarajStrings.tr.history,
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: IconButton.filled(
                  tooltip: GarajStrings.tr.uiYeniKayitEkle,
                  style: IconButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    minimumSize: const Size(56, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  onPressed: onAdd,
                  icon: const Icon(Icons.add_rounded, size: 28),
                ),
              ),
              _item(
                context,
                2,
                Icons.pie_chart_outline_rounded,
                Icons.pie_chart_rounded,
                GarajStrings.tr.uiMasraflarSekmesi,
              ),
              _item(
                context,
                3,
                Icons.directions_car_outlined,
                Icons.directions_car_filled_rounded,
                GarajStrings.tr.myVehicle,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context,
    int index,
    IconData icon,
    IconData selectedIcon,
    String label,
  ) {
    final p = context.palette;
    final selected = shell.currentIndex == index;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => shell.goBranch(
            index,
            initialLocation: index == shell.currentIndex,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 52,
                  height: 30,
                  decoration: BoxDecoration(
                    color: selected ? p.soft(p.accent) : Colors.transparent,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    selected ? selectedIcon : icon,
                    size: 22,
                    color: selected ? p.accent : p.inkMuted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: context.text.labelMedium?.copyWith(
                    fontSize: 12,
                    color: selected ? p.ink : p.inkMuted,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
