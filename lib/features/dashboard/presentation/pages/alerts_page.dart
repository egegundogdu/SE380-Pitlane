part of '../garage_pages.dart';

Future<void> showAlerts(BuildContext context) =>
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => const _AlertsPage()));

class _AlertsPage extends ConsumerWidget {
  const _AlertsPage();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(garageProvider), v = s.activeVehicle;
    final alerts = v == null
        ? <DomainAlert>[]
        : DomainRules.alerts(
            vehicle: v,
            services: s.serviceRecords,
            readings: DomainRules.odometerLog(
              manual: s.readings,
              fuel: s.fuelEntries,
              services: s.serviceRecords,
              vehicleId: v.id,
            ),
            issues: s.issues,
          );
    // Grouped by what to do about them: now, soon, when convenient.
    final groups = [
      (GarajStrings.tr.uiHemenIlgilen, AlertSeverity.critical),
      (GarajStrings.tr.uiYakindaIlgilen, AlertSeverity.warning),
      (GarajStrings.tr.uiBilgiNotlari, AlertSeverity.info),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text(GarajStrings.tr.uiUyarilarVeIhtiyaclar),
        actions: [
          IconButton(
            tooltip: GarajStrings.tr.uiSorunEkle,
            onPressed: () => showIssueForm(context),
            icon: Icon(Icons.add_rounded, color: context.palette.accent),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (alerts.isEmpty)
            EmptyState(
              icon: Icons.verified_outlined,
              title: GarajStrings.tr.uiHerSeyTamam,
              message: GarajStrings.tr.uiAcikBirUyarinYok,
            ),
          for (final (title, severity) in groups)
            if (alerts.any((a) => a.severity == severity)) ...[
              SectionHeading(title),
              PanelList(
                inset: 68,
                children: [
                  for (final alert in alerts.where(
                    (a) => a.severity == severity,
                  ))
                    PanelRow(
                      leading: ToneIcon(switch (severity) {
                        AlertSeverity.critical => Icons.error_outline_rounded,
                        AlertSeverity.warning => Icons.schedule_rounded,
                        AlertSeverity.info => Icons.info_outline_rounded,
                      }, color: context.palette.tone(_severityTone(severity))),
                      title: alert.title,
                      subtitle: alert.message,
                      trailing: Icon(
                        Icons.chevron_right_rounded,
                        color: context.palette.inkMuted,
                      ),
                      onTap: () => _actOnAlert(context, ref, alert),
                    ),
                ],
              ),
            ],
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: () => showIssueForm(context),
            icon: const Icon(Icons.add_rounded),
            label: Text(GarajStrings.tr.uiIhtiyacSorunEkle),
          ),
        ],
      ),
    );
  }
}

void _actOnAlert(BuildContext context, WidgetRef ref, DomainAlert alert) {
  final s = ref.read(garageProvider);
  if (alert.sourceType == 'manual' || alert.sourceType == 'issue') {
    final issue = s.issues.where((i) => i.id == alert.sourceId).firstOrNull;
    if (issue != null) {
      showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(issue.title),
          content: Text(
            GarajStrings.tr.uiSorunuGiderdiysenCozulduOlarakIsaretleyebilirsin,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(GarajStrings.tr.uiKapat),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(c);
                _run(
                  context,
                  () => ref.read(garageProvider.notifier).resolveIssue(issue),
                );
              },
              child: Text(GarajStrings.tr.uiCozuldu),
            ),
          ],
        ),
      );
      return;
    }
  }
  if (alert.id.endsWith(':service')) {
    showServiceForm(context);
  } else if (alert.id.endsWith(':odometer')) {
    showKmForm(context);
  } else if (s.activeVehicle != null) {
    showVehicleForm(context, vehicle: s.activeVehicle);
  }
}
