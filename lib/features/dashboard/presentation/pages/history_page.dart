part of '../garage_pages.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});
  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  String filter = 'all';
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(garageProvider);
    final records =
        s.vehicleServiceRecords
            .where((r) => filter == 'all' || r.type == filter)
            .toList()
          ..sort((a, b) => b.performedOn.compareTo(a.performedOn));
    final total = records.fold(0, (sum, r) => sum + r.totalCostKurus);
    return _PageFrame(
      title: GarajStrings.tr.history,
      trailing: IconButton(
        tooltip: GarajStrings.tr.uiBakimEkle,
        onPressed: () => s.activeVehicle == null
            ? showVehicleForm(context)
            : showServiceForm(context),
        icon: Icon(Icons.add_circle_outline, color: context.palette.accent),
      ),
      children: s.activeVehicle == null
          ? const [NoVehicle()]
          : [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: {'all': GarajStrings.tr.uiTumu, ...serviceLabels}
                      .entries
                      .map(
                        (e) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(e.value),
                            selected: filter == e.key,
                            onSelected: (_) => setState(() => filter = e.key),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 16),
              if (records.isEmpty)
                EmptyState(
                  icon: Icons.history_rounded,
                  title: GarajStrings.tr.uiBakimGecmisinBuradaBasliyor,
                  message: GarajStrings
                      .tr
                      .uiYapilanIslemleriDegisenParcalariVeKilometreyi,
                  action: GarajStrings.tr.uiBakimEkle,
                  onAction: () => showServiceForm(context),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    GarajStrings.tr.uiKayitToplam(
                      records.length.toString(),
                      money(total),
                    ),
                    style: context.text.bodySmall,
                  ),
                ),
              for (var i = 0; i < records.length; i++)
                _TimelineEntry(
                  record: records[i],
                  firstOfYear:
                      i == 0 ||
                      records[i - 1].performedOn.year !=
                          records[i].performedOn.year,
                  last: i == records.length - 1,
                ),
              if (records.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  GarajStrings.tr.uiDuzenlemekIcinBirBakimKaydinaDokun,
                  textAlign: TextAlign.center,
                  style: context.text.bodySmall,
                ),
              ],
            ],
    );
  }
}

IconData _serviceIcon(String type) => switch (type) {
  'periodic' => Icons.build_outlined,
  'oil' => Icons.oil_barrel_outlined,
  'inspection' => Icons.fact_check_outlined,
  'repair' => Icons.handyman_outlined,
  'tires' => Icons.tire_repair_outlined,
  'battery' => Icons.battery_charging_full_outlined,
  'brakes' => Icons.album_outlined,
  _ => Icons.miscellaneous_services_outlined,
};

/// One logbook line: the date in its own column, a rail joining entries.
class _TimelineEntry extends StatelessWidget {
  const _TimelineEntry({
    required this.record,
    required this.firstOfYear,
    required this.last,
  });
  final ServiceRecord record;
  final bool firstOfYear, last;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final meta = [
      if (record.km != null) kmText(record.km!),
      if (record.workshop.isNotEmpty) record.workshop,
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (firstOfYear)
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 10),
            child: Text(
              GarajStrings.tr.uiText4((record.performedOn.year).toString()),
              style: context.text.titleMedium?.measurement.copyWith(
                color: p.inkMuted,
              ),
            ),
          ),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 44,
                child: Column(
                  children: [
                    const SizedBox(height: 12),
                    Text(
                      DateFormat('d', 'tr_TR').format(record.performedOn),
                      style: context.text.titleLarge?.measurement,
                    ),
                    Text(
                      trUpper(
                        DateFormat('MMM', 'tr_TR').format(record.performedOn),
                      ),
                      style: context.text.labelSmall?.copyWith(
                        color: p.inkMuted,
                      ),
                    ),
                    if (!last)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Container(width: 1, color: p.line),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PanelCard(
                    padding: const EdgeInsets.all(14),
                    onTap: () => showServiceForm(context, record: record),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ToneIcon(
                              _serviceIcon(record.type),
                              color: p.accent,
                              size: 36,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    record.title,
                                    style: context.text.titleSmall,
                                  ),
                                  if (meta.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(meta, style: context.text.bodySmall),
                                  ],
                                ],
                              ),
                            ),
                            if (record.totalCostKurus > 0) ...[
                              const SizedBox(width: 8),
                              Text(
                                money(record.totalCostKurus),
                                style: context.text.titleSmall?.measurement,
                              ),
                            ],
                          ],
                        ),
                        if (record.parts.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: record.parts
                                .map(
                                  (part) => StatusPill(
                                    part.label,
                                    tone: Tone.neutral,
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                        if (record.resetsInterval) ...[
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Icon(
                                Icons.restart_alt_rounded,
                                size: 16,
                                color: p.inkMuted,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  GarajStrings.tr.uiSayaciSifirladi,
                                  style: context.text.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
