part of '../garage_pages.dart';

/// Özet answers two questions above the fold: is the car fine, what is next.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(garageProvider);
    final v = s.activeVehicle;
    if (v == null) {
      return _PageFrame(
        eyebrow: GarajStrings.tr.overview,
        title: GarajStrings.tr.uiGarajinaHosGeldin,
        children: const [NoVehicle()],
      );
    }
    final now = clock.now();
    final schedule = DomainRules.nextService(
      vehicle: v,
      services: s.serviceRecords,
      currentKm: s.currentKm,
      now: now,
    );
    final readings = DomainRules.odometerLog(
      manual: s.readings,
      fuel: s.fuelEntries,
      services: s.serviceRecords,
      vehicleId: v.id,
    );
    final latest = DomainRules.latestReading(readings, vehicleId: v.id);
    final alerts = DomainRules.alerts(
      vehicle: v,
      services: s.serviceRecords,
      readings: readings,
      issues: s.issues,
    );
    final stations = DomainRules.recentStations(
      fuel: s.fuelEntries,
      stations: s.stations,
      vehicleId: v.id,
    );
    final attention = alerts
        .where((a) => a.severity != AlertSeverity.info)
        .length;
    return _PageFrame(
      eyebrow: GarajStrings.tr.overview,
      title: attention == 0
          ? GarajStrings.tr.uiHerSeyYolunda
          : GarajStrings.tr.uiKonuDikkatIstiyor(attention.toString()),
      trailing: IconButton(
        tooltip: GarajStrings.tr.uiTumUyarilar,
        onPressed: () => showAlerts(context),
        icon: Badge(
          isLabelVisible: alerts.isNotEmpty,
          label: Text(GarajStrings.tr.uiText4((alerts.length).toString())),
          child: const Icon(Icons.notifications_none_rounded),
        ),
      ),
      children: [
        _ServiceCard(
          vehicle: v,
          schedule: schedule,
          currentKm: s.currentKm,
          latest: latest,
        ),
        SectionHeading(
          GarajStrings.tr.uiGundem,
          action: GarajStrings.tr.uiTumu,
          onAction: () => showAlerts(context),
        ),
        _Agenda(vehicle: v, alerts: alerts, limit: 5),
        SectionHeading(GarajStrings.tr.uiBuAy),
        _MonthMetrics(now: now),
        SectionHeading(GarajStrings.tr.uiSonYakitDuraklarin),
        if (stations.isEmpty)
          EmptyState(
            icon: Icons.local_gas_station_outlined,
            title: GarajStrings.tr.uiIlkDuraginiKaydet,
            message: GarajStrings.tr.uiYakitAldiginSon5FarkliIstasyon,
            action: GarajStrings.tr.uiYakitEkle,
            onAction: () => showFuelForm(context),
          )
        else
          _StationsCard(stations: stations),
      ],
    );
  }
}

/// The service interval as two instrument scales, kilometre and time; the
/// nearer limit leads in large type because whichever comes first decides.
class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.vehicle,
    required this.schedule,
    required this.currentKm,
    required this.latest,
  });
  final Vehicle vehicle;
  final ServiceSchedule schedule;
  final int currentKm;
  final OdometerReading? latest;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final tone = _scheduleTone(schedule.status);
    final color = tone == Tone.ok ? p.ink : p.tone(tone);
    final odometer = Column(
      children: [
        const Divider(height: 28),
        Row(
          children: [
            Icon(Icons.speed_outlined, size: 20, color: p.inkMuted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kmText(currentKm),
                    style: context.text.titleMedium?.measurement,
                  ),
                  Text(
                    GarajStrings.tr.uiBeyan(dateText(latest?.readOn)),
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
            TextButton(
              onPressed: () => showKmForm(context),
              child: Text(GarajStrings.tr.uiGuncelle),
            ),
          ],
        ),
      ],
    );
    if (!schedule.hasInformation) {
      return PanelCard(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    trUpper(GarajStrings.tr.uiSonrakiBakimEtiketi),
                    style: context.text.labelSmall?.copyWith(color: p.inkMuted),
                  ),
                ),
                StatusPill(GarajStrings.tr.uiBilgiGerekli, tone: Tone.neutral),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              GarajStrings.tr.maintenanceInfoRequired,
              style: context.text.headlineSmall,
            ),
            const SizedBox(height: 6),
            Text(
              GarajStrings.tr.uiSonBakiminiEkleyerekTakibeBasla,
              style: context.text.bodyMedium?.copyWith(color: p.inkMuted),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => showServiceForm(context),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: Text(GarajStrings.tr.uiSonBakimiEkle),
            ),
            odometer,
          ],
        ),
      );
    }
    final byKm = schedule.limitedByKm;
    final remaining = byKm ? schedule.remainingKm! : schedule.remainingDays!;
    // Wording follows the status, not the sign of one number; the leading
    // limit is always the passed one when any limit is passed.
    final overdue = schedule.status == ServiceStatus.overdue;
    final hero = byKm
        ? kmText(remaining.abs())
        : GarajStrings.tr.uiGun(remaining.abs().toString());
    final label = overdue
        ? GarajStrings.tr.uiBakimGecti
        : GarajStrings.tr.uiBakimaKalan;
    final rule = schedule.dueDate != null && schedule.dueKm != null
        ? GarajStrings.tr.uiHangisiOnceGelirse(
            dateText(schedule.dueDate),
            kmText(schedule.dueKm!),
          )
        : GarajStrings.tr.uiSonrakiBakimTarihi(
            schedule.dueDate != null
                ? dateText(schedule.dueDate)
                : kmText(schedule.dueKm!),
          );
    final status = _scheduleLabel(schedule.status);
    final meterColor = tone == Tone.ok ? p.accent : p.tone(tone);
    Widget meter(String name, double? progress, String range, bool leads) =>
        Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    name,
                    style: context.text.labelMedium?.copyWith(
                      color: leads ? p.ink : p.inkMuted,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      range,
                      textAlign: TextAlign.end,
                      style: context.text.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              TickMeter(
                progress: progress ?? 0,
                color: leads ? meterColor : meterColor.withValues(alpha: .45),
              ),
            ],
          ),
        );
    final baseline = schedule.baseline!;
    return PanelCard(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            container: true,
            label: GarajStrings.tr.uiBakimOzetiSemantik(
              label,
              hero,
              rule,
              status,
            ),
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          trUpper(label),
                          style: context.text.labelSmall?.copyWith(
                            color: p.inkMuted,
                          ),
                        ),
                      ),
                      StatusPill(
                        status,
                        tone: tone,
                        icon: switch (schedule.status) {
                          ServiceStatus.overdue => Icons.error_outline_rounded,
                          ServiceStatus.approaching => Icons.schedule_rounded,
                          _ => Icons.check_circle_outline_rounded,
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      hero,
                      style: context.text.displayLarge?.copyWith(color: color),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(rule, style: context.text.bodySmall),
                  if (schedule.dueKm != null && baseline.km != null)
                    meter(
                      GarajStrings.tr.uiKilometre,
                      schedule.kmProgress,
                      GarajStrings.tr.uiAralik(
                        NumberFormat.decimalPattern('tr_TR')
                            .format(baseline.km),
                        kmText(schedule.dueKm!),
                      ),
                      byKm,
                    ),
                  if (schedule.dueDate != null)
                    meter(
                      GarajStrings.tr.uiSure,
                      schedule.timeProgress,
                      GarajStrings.tr.uiAralik(
                        DateFormat(
                          'MMM yyyy',
                          'tr_TR',
                        ).format(baseline.performedOn),
                        DateFormat(
                          'MMM yyyy',
                          'tr_TR',
                        ).format(schedule.dueDate!),
                      ),
                      !byKm,
                    ),
                ],
              ),
            ),
          ),
          odometer,
        ],
      ),
    );
  }
}

/// Alerts and the dates still ahead in one list, the most urgent first.
class _Agenda extends ConsumerWidget {
  const _Agenda({required this.vehicle, required this.alerts, this.limit});
  final Vehicle vehicle;
  final List<DomainAlert> alerts;
  final int? limit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final documents = {
      'inspection': (
        GarajStrings.tr.uiMuayene,
        vehicle.inspectionDue,
        Icons.fact_check_outlined,
      ),
      'insurance': (
        GarajStrings.tr.uiTrafikSigortasi,
        vehicle.trafficInsuranceDue,
        Icons.shield_outlined,
      ),
      'casco': (
        GarajStrings.tr.uiKasko,
        vehicle.cascoDue,
        Icons.verified_user_outlined,
      ),
    };
    IconData iconFor(DomainAlert alert) {
      final key = alert.id.substring(alert.id.indexOf(':') + 1);
      if (documents[key] case final document?) return document.$3;
      if (alert.sourceType == 'issue') return Icons.report_problem_outlined;
      return switch (key) {
        'service' => Icons.build_outlined,
        'odometer' => Icons.speed_outlined,
        _ => Icons.info_outline_rounded,
      };
    }

    final rows = <Widget>[
      for (final alert in alerts)
        () {
          final key = alert.id.substring(alert.id.indexOf(':') + 1);
          final date = documents[key]?.$2;
          final days = date == null ? null : DomainRules.daysUntil(date);
          final tone = _severityTone(alert.severity);
          return PanelRow(
            leading: ToneIcon(iconFor(alert), color: p.tone(tone)),
            title: alert.title,
            subtitle: date == null ? alert.message : dateText(date),
            trailing: days == null
                ? Icon(Icons.chevron_right_rounded, color: p.inkMuted)
                : StatusPill(_deadlineText(days), tone: tone),
            onTap: () => _actOnAlert(context, ref, alert),
          );
        }(),
      // Dates comfortably ahead are not alerts, but they belong here.
      for (final entry
          in documents.entries
              .where(
                (e) =>
                    e.value.$2 != null &&
                    !alerts.any((a) => a.id.endsWith(':${e.key}')),
              )
              .toList()
            ..sort((a, b) => a.value.$2!.compareTo(b.value.$2!)))
        PanelRow(
          leading: ToneIcon(entry.value.$3, color: p.inkMuted),
          title: entry.value.$1,
          subtitle: dateText(entry.value.$2),
          trailing: StatusPill(
            _deadlineText(DomainRules.daysUntil(entry.value.$2!)),
            tone: Tone.neutral,
          ),
          onTap: () => showVehicleForm(context, vehicle: vehicle),
        ),
    ];
    if (rows.isEmpty) {
      return PanelList(
        children: [
          PanelRow(
            leading: ToneIcon(Icons.verified_outlined, color: p.ok),
            title: GarajStrings.tr.uiGundemBos,
            subtitle: GarajStrings.tr.uiGundemBosAciklama,
          ),
        ],
      );
    }
    return PanelList(
      inset: 68,
      children: limit == null ? rows : rows.take(limit!).toList(),
    );
  }
}

/// This month at a glance: what was spent and how much fuel went in.
class _MonthMetrics extends ConsumerWidget {
  const _MonthMetrics({required this.now});
  final DateTime now;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(garageProvider);
    final month = ReportPeriod.current(ReportGranularity.month, now: now);
    final ledger = s.ledger
        .where((e) => e.vehicleId == s.activeVehicle?.id)
        .toList();
    final spent = DomainRules.aggregate(ledger, month).totalKurus;
    final before = DomainRules.aggregate(ledger, month.previous()).totalKurus;
    final fuel = DomainRules.fuelSummaries(
      s.vehicleFuelEntries.where(
        (f) => month.contains(istanbulDate(f.filledAt)),
      ),
    );
    final liters = fuel.fold(0, (n, f) => n + f.totalLitersMilli);
    final fuelKurus = fuel.fold(0, (n, f) => n + f.totalKurus);
    final average = liters == 0
        ? null
        : (fuelKurus * 1000 + liters ~/ 2) ~/ liters;
    void openExpenses() => GoRouter.maybeOf(context)?.go('/expenses');
    final tiles = [
      MetricTile(
        label: GarajStrings.tr.uiHarcama,
        value: money(spent),
        caption: GarajStrings.tr.uiGecenAy(money(before)),
        icon: Icons.account_balance_wallet_outlined,
        onTap: openExpenses,
      ),
      MetricTile(
        label: GarajStrings.tr.uiYakit,
        value: GarajStrings.tr.uiL(
          NumberFormat('#,##0.0', 'tr_TR').format(liters / 1000),
        ),
        caption: average == null
            ? GarajStrings.tr.uiBuAyYakitYok
            : GarajStrings.tr.uiOrtalamaFiyat(money(average, decimals: true)),
        icon: Icons.local_gas_station_outlined,
        onTap: openExpenses,
      ),
    ];
    if (MediaQuery.textScalerOf(context).scale(1) > 1.6) {
      return Column(children: [tiles[0], const SizedBox(height: 10), tiles[1]]);
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: tiles[0]),
          const SizedBox(width: 10),
          Expanded(child: tiles[1]),
        ],
      ),
    );
  }
}
