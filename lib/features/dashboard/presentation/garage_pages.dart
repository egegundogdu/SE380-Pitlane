import '../../../l10n/garaj_strings.dart';

import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/application/appearance.dart';
import '../../../core/application/failures.dart';
import '../../../core/application/garage_controller.dart';
import '../../../core/domain/domain.dart';
import '../../../core/theme/garaj_theme.dart';
import '../../../core/widgets/garaj_widgets.dart';
import '../../vehicle/presentation/record_forms.dart';

part 'pages/add_menu.dart';
part 'pages/alerts_page.dart';
part 'pages/dashboard_page.dart';
part 'pages/expenses_page.dart';
part 'pages/history_page.dart';
part 'pages/settings_page.dart';
part 'pages/stations.dart';
part 'pages/vehicle_page.dart';

const _pagePadding = EdgeInsets.fromLTRB(16, 4, 16, 32);

/// Every tab: a quiet eyebrow, a title that says something, the vehicle the
/// page is about, then sections that fade in once in reading order.
class _PageFrame extends ConsumerWidget {
  const _PageFrame({
    required this.title,
    required this.children,
    this.eyebrow,
    this.trailing,
  });
  final String title;
  final String? eyebrow;
  final List<Widget> children;
  final Widget? trailing;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vehicle = ref.watch(garageProvider).activeVehicle;
    final p = context.palette;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: () => ref.read(garageProvider.notifier).refresh(),
        color: p.accent,
        backgroundColor: p.surface,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 8, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (eyebrow != null) ...[
                                    Text(
                                      trUpper(eyebrow!),
                                      style: context.text.labelSmall?.copyWith(
                                        color: p.inkMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                  ],
                                  Text(
                                    title,
                                    style: context.text.headlineMedium,
                                  ),
                                ],
                              ),
                            ),
                            ?trailing,
                          ],
                        ),
                        if (vehicle != null) ...[
                          const SizedBox(height: 12),
                          _VehicleSwitcher(vehicle: vehicle),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: _pagePadding,
              sliver: SliverToBoxAdapter(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < children.length; i++)
                          Reveal(index: i, child: children[i]),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The plate is the vehicle's name in Türkiye; it opens the garage list.
class _VehicleSwitcher extends ConsumerWidget {
  const _VehicleSwitcher({required this.vehicle});
  final Vehicle vehicle;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final state = ref.watch(garageProvider);
    return Semantics(
      button: true,
      label: GarajStrings.tr.uiAracDegistir,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          builder: (sheetContext) => SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    GarajStrings.tr.uiGarajim,
                    style: context.text.titleLarge,
                  ),
                ),
                for (final v in state.vehicles)
                  PanelRow(
                    leading: PlateBadge(v.plate, size: PlateSize.small),
                    title: GarajStrings.tr.uiText2(v.brand, v.model),
                    subtitle: v.engine.isEmpty
                        ? '${v.year}'
                        : GarajStrings.tr.uiText3('${v.year}', v.engine),
                    trailing: v.id == vehicle.id
                        ? Icon(Icons.check_rounded, color: p.accent)
                        : null,
                    onTap: () {
                      ref.read(garageProvider.notifier).selectVehicle(v.id);
                      Navigator.pop(sheetContext);
                    },
                  ),
                PanelRow(
                  leading: Icon(Icons.add_rounded, color: p.accent),
                  title: GarajStrings.tr.addVehicle,
                  titleStyle: context.text.titleSmall?.copyWith(
                    color: p.accent,
                  ),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    showVehicleForm(context);
                  },
                ),
              ],
            ),
          ),
        ),
        child: Padding(
          // 26 dp plate + 11 + 11: a full 48 dp touch target.
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              PlateBadge(vehicle.plate, size: PlateSize.small),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  GarajStrings.tr.uiText2(vehicle.brand, vehicle.model),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.titleSmall,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.expand_more_rounded, size: 20, color: p.inkMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class NoVehicle extends StatelessWidget {
  const NoVehicle({super.key});
  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 24),
      const CarIllustration(),
      const SizedBox(height: 24),
      EmptyState(
        icon: Icons.directions_car_outlined,
        title: GarajStrings.tr.uiGarajinSeniBekliyor,
        message: GarajStrings.tr.uiIlkAraciniEkleYakitiniBakiminiVe,
        action: GarajStrings.tr.uiIlkAracimiEkle,
        onAction: () => showVehicleForm(context),
      ),
    ],
  );
}

String _scheduleLabel(ServiceStatus status) => switch (status) {
  ServiceStatus.unknown => GarajStrings.tr.uiBilgiGerekli,
  ServiceStatus.normal => GarajStrings.tr.uiNormal,
  ServiceStatus.approaching => GarajStrings.tr.uiYaklasiyor,
  ServiceStatus.overdue => GarajStrings.tr.uiGecikti,
};

Tone _scheduleTone(ServiceStatus status) => switch (status) {
  ServiceStatus.unknown => Tone.neutral,
  ServiceStatus.normal => Tone.ok,
  ServiceStatus.approaching => Tone.warn,
  ServiceStatus.overdue => Tone.danger,
};

Tone _severityTone(AlertSeverity severity) => switch (severity) {
  AlertSeverity.info => Tone.info,
  AlertSeverity.warning => Tone.warn,
  AlertSeverity.critical => Tone.danger,
};

/// A deadline's urgency: past, inside 30 days, or comfortably ahead.
Tone _deadlineTone(int days) => days < 0
    ? Tone.danger
    : days <= 30
    ? Tone.warn
    : Tone.neutral;

String _deadlineText(int days) => days < 0
    ? GarajStrings.tr.uiGunGecti((-days).toString())
    : GarajStrings.tr.uiGun(days.toString());

IconData _categoryIcon(String category) => switch (category) {
  'fuel' => Icons.local_gas_station_outlined,
  'service' => Icons.build_outlined,
  'insurance' => Icons.shield_outlined,
  'tax_fees' => Icons.account_balance_outlined,
  'parking_toll' => Icons.local_parking_outlined,
  'wash' => Icons.local_car_wash_outlined,
  'fines' => Icons.gavel_outlined,
  _ => Icons.receipt_long_outlined,
};

String _periodLabel(ReportPeriod p) => switch (p.granularity) {
  ReportGranularity.week => GarajStrings.tr.uiText6(
    (DateFormat('d MMM', 'tr_TR').format(p.start)).toString(),
    (DateFormat(
      'd MMM yyyy',
      'tr_TR',
    ).format(p.endExclusive.subtract(const Duration(days: 1)))).toString(),
  ),
  ReportGranularity.month => DateFormat('MMMM yyyy', 'tr_TR').format(p.start),
  ReportGranularity.year => GarajStrings.tr.uiText4((p.start.year).toString()),
};

void _editLedger(BuildContext context, WidgetRef ref, LedgerEntry e) {
  final s = ref.read(garageProvider);
  switch (e.sourceType) {
    case 'fuel':
      final f = s.fuelEntries.where((r) => r.id == e.sourceId).firstOrNull;
      if (f != null) showFuelForm(context, entry: f);
    case 'service':
      final r = s.serviceRecords.where((r) => r.id == e.sourceId).firstOrNull;
      if (r != null) showServiceForm(context, record: r);
    default:
      final x = s.expenses.where((r) => r.id == e.sourceId).firstOrNull;
      if (x != null) showExpenseForm(context, expense: x);
  }
}

Future<void> _run(BuildContext context, Future<void> Function() action) async {
  try {
    await action();
  } catch (e) {
    if (context.mounted) {
      notify(context, userMessage(e));
    }
  }
}
