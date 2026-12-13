part of '../garage_pages.dart';

class ExpensesPage extends ConsumerStatefulWidget {
  const ExpensesPage({super.key});
  @override
  ConsumerState<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends ConsumerState<ExpensesPage> {
  ReportPeriod period = ReportPeriod.current(ReportGranularity.month);
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(garageProvider);
    final ledger = s.ledger
        .where((e) => e.vehicleId == s.activeVehicle?.id)
        .toList();
    final summary = DomainRules.aggregate(ledger, period);
    final previous = DomainRules.aggregate(ledger, period.previous());
    return _PageFrame(
      title: GarajStrings.tr.uiMasraflarSekmesi,
      trailing: IconButton(
        tooltip: GarajStrings.tr.uiMasrafEkle,
        onPressed: () => s.activeVehicle == null
            ? showVehicleForm(context)
            : showExpenseForm(context),
        icon: Icon(Icons.add_circle_outline, color: context.palette.accent),
      ),
      children: s.activeVehicle == null
          ? const [NoVehicle()]
          : [
              SegmentedButton<ReportGranularity>(
                segments: [
                  ButtonSegment(
                    value: ReportGranularity.week,
                    label: Text(GarajStrings.tr.uiHafta),
                  ),
                  ButtonSegment(
                    value: ReportGranularity.month,
                    label: Text(GarajStrings.tr.uiAy),
                  ),
                  ButtonSegment(
                    value: ReportGranularity.year,
                    label: Text(GarajStrings.tr.uiYil),
                  ),
                ],
                selected: {period.granularity},
                showSelectedIcon: false,
                onSelectionChanged: (v) =>
                    setState(() => period = ReportPeriod.current(v.first)),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    tooltip: GarajStrings.tr.uiOncekiDonem,
                    onPressed: () => setState(() => period = period.previous()),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Text(
                      _periodLabel(period),
                      textAlign: TextAlign.center,
                      style: context.text.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: GarajStrings.tr.uiSonrakiDonem,
                    onPressed: () => setState(() => period = period.next()),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _SummaryCard(summary: summary, previous: previous),
              SectionHeading(GarajStrings.tr.uiSon6DonemeBakis),
              PanelCard(
                padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
                child: _TrendChart(ledger: ledger, period: period),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => ExpenseDetailPage(initialPeriod: period),
                  ),
                ),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: Text(GarajStrings.tr.uiDetayliRaporuAc),
              ),
              SectionHeading(GarajStrings.tr.uiSonKayitlar),
              if (ledger.isEmpty)
                EmptyState(
                  icon: Icons.account_balance_wallet_outlined,
                  title: GarajStrings.tr.uiIlkMasrafiniEkle,
                  message: GarajStrings.tr.uiYakitVeBakimKayitlarinDaOtomatik,
                  action: GarajStrings.tr.uiMasrafEkle,
                  onAction: () => showExpenseForm(context),
                )
              else
                PanelList(
                  inset: 64,
                  children: (ledger..sort((a, b) => b.date.compareTo(a.date)))
                      .take(5)
                      .map((e) => _LedgerRow(entry: e))
                      .toList(),
                ),
            ],
    );
  }
}

/// Total first, then where it went: the donut for shape, bars for reading.
class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary, required this.previous});
  final ExpenseSummary summary;
  final ExpenseSummary previous;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final labels = summary.categories
        .map((e) => categoryLabels[e.category] ?? e.category)
        .toList();
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          trUpper(GarajStrings.tr.uiToplam),
          style: context.text.labelSmall?.copyWith(color: p.inkMuted),
        ),
        const SizedBox(height: 4),
        Text(money(summary.totalKurus), style: context.text.displayMedium),
        const SizedBox(height: 2),
        Text(
          GarajStrings.tr.uiOncekiDonemToplami(money(previous.totalKurus)),
          style: context.text.bodySmall,
        ),
      ],
    );
    if (summary.categories.isEmpty) {
      return PanelCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header,
            const SizedBox(height: 16),
            InfoNote(GarajStrings.tr.uiBuDonemdeHenuzBirHarcamaYok),
          ],
        ),
      );
    }
    final donut = ExpenseDonut(
      values: summary.categories.map((e) => e.amountKurus).toList(),
      labels: labels,
      total: summary.totalKurus,
      colors: summary.categories.map((e) => p.category(e.category)).toList(),
      size: 132,
      showTotal: false,
    );
    final legend = Column(
      children: [
        for (var i = 0; i < summary.categories.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
            child: _LegendRow(
              color: p.category(summary.categories[i].category),
              label: labels[i],
              percentage: summary.categories[i].percentage,
              amountKurus: summary.categories[i].amountKurus,
            ),
          ),
      ],
    );
    return PanelCard(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide =
              constraints.maxWidth >= 320 &&
              MediaQuery.textScalerOf(context).scale(1) < 1.3;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Row(
                  children: [
                    Expanded(child: header),
                    const SizedBox(width: 12),
                    donut,
                  ],
                )
              else ...[
                header,
                const SizedBox(height: 16),
                Center(child: donut),
              ],
              const SizedBox(height: 18),
              legend,
            ],
          );
        },
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.percentage,
    required this.amountKurus,
  });
  final Color color;
  final String label;
  final int percentage;
  final int amountKurus;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // The label on the left, share and sum on the right. When they do not
      // fit side by side (a large sum at a large text size), share and sum
      // move to the next line, and if need be under each other.
      SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(child: Text(label, style: context.text.bodyMedium)),
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Text(
                  GarajStrings.tr.uiText5('$percentage'),
                  style: context.text.bodySmall,
                ),
                Text(
                  money(amountKurus),
                  style: context.text.titleSmall?.measurement,
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: percentage / 100,
          minHeight: 4,
          color: color,
          backgroundColor: context.palette.raised,
        ),
      ),
    ],
  );
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.ledger, required this.period});
  final List<LedgerEntry> ledger;
  final ReportPeriod period;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final periods = List.generate(6, (i) => period.previous(5 - i));
    final sums = periods.map((x) => DomainRules.aggregate(ledger, x)).toList();
    final max = sums.fold(1, (m, s) => math.max(m, s.totalKurus));
    const plot = 120.0;
    return Semantics(
      container: true,
      label: GarajStrings.tr.uiSonAltiDoneminHarcamalari(
        (List.generate(
          6,
          (i) => GarajStrings.tr.uiText2(
            (_periodLabel(periods[i])).toString(),
            (money(sums[i].totalKurus)).toString(),
          ),
        ).join(', ')).toString(),
      ),
      child: ExcludeSemantics(
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(6, (i) {
                final current = i == 5;
                final height = sums[i].totalKurus == 0
                    ? 4.0
                    : math.max(6.0, plot * sums[i].totalKurus / max);
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            sums[i].totalKurus == 0
                                ? GarajStrings.tr.uiText11
                                : money(sums[i].totalKurus),
                            style: context.text.bodySmall?.copyWith(
                              fontSize: 12,
                              color: current ? p.ink : p.inkMuted,
                              fontWeight: current
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        // Earlier periods recede so the selected one reads first.
                        Opacity(
                          opacity: current ? 1 : .55,
                          child: Container(
                            width: 26,
                            height: height,
                            clipBehavior: Clip.antiAlias,
                            decoration: BoxDecoration(
                              color: p.raised,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Column(
                              children: sums[i].categories
                                  .map(
                                    (c) => Expanded(
                                      flex: c.amountKurus,
                                      child: Container(
                                        color: p.category(c.category),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
            const SizedBox(height: 10),
            Divider(color: p.line),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < periods.length; i++)
                  Expanded(
                    child: Text(
                      switch (periods[i].granularity) {
                        ReportGranularity.week => DateFormat(
                          'd/M',
                        ).format(periods[i].start),
                        ReportGranularity.month => DateFormat(
                          'MMM',
                          'tr_TR',
                        ).format(periods[i].start),
                        ReportGranularity.year => GarajStrings.tr.uiText4(
                          (periods[i].start.year).toString(),
                        ),
                      },
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: context.text.labelMedium?.copyWith(
                        fontSize: 12,
                        color: i == 5 ? p.ink : p.inkMuted,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ExpenseDetailPage extends ConsumerStatefulWidget {
  const ExpenseDetailPage({super.key, required this.initialPeriod});
  final ReportPeriod initialPeriod;
  @override
  ConsumerState<ExpenseDetailPage> createState() => _ExpenseDetailPageState();
}

class _ExpenseDetailPageState extends ConsumerState<ExpenseDetailPage> {
  String category = 'all', query = '';
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final s = ref.watch(garageProvider);
    final all = s.ledger
        .where(
          (e) =>
              e.vehicleId == s.activeVehicle?.id &&
              widget.initialPeriod.contains(e.date),
        )
        .toList();
    final entries =
        all
            .where(
              (e) =>
                  (category == 'all' || e.category == category) &&
                  (query.isEmpty ||
                      e.title.toLowerCase().contains(query.toLowerCase())),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final summary = DomainRules.aggregate(all, widget.initialPeriod);
    final fuel = DomainRules.fuelSummaries(
      s.vehicleFuelEntries.where(
        (f) => widget.initialPeriod.contains(istanbulDate(f.filledAt)),
      ),
    );
    // The list reads like a statement: grouped by day, newest first.
    final days = <DateTime, List<LedgerEntry>>{};
    for (final entry in entries) {
      days.putIfAbsent(dateOnly(entry.date), () => []).add(entry);
    }
    return Scaffold(
      appBar: AppBar(title: Text(GarajStrings.tr.uiDetayliRapor)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(
            _periodLabel(widget.initialPeriod),
            style: context.text.bodyMedium?.copyWith(color: p.inkMuted),
          ),
          const SizedBox(height: 4),
          Text(money(summary.totalKurus), style: context.text.displayMedium),
          const SizedBox(height: 20),
          TextField(
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search_rounded),
              hintText: GarajStrings.tr.uiKayitlardaAra,
            ),
            onChanged: (v) => setState(() => query = v),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: {'all': GarajStrings.tr.uiTumu, ...categoryLabels}
                  .entries
                  .map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: category == e.key,
                        onSelected: (_) => setState(() => category = e.key),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          if (summary.categories.isNotEmpty) ...[
            SectionHeading(GarajStrings.tr.uiKategoriler),
            PanelCard(
              child: Column(
                children: [
                  for (var i = 0; i < summary.categories.length; i++)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                      child: _LegendRow(
                        color: p.category(summary.categories[i].category),
                        label:
                            categoryLabels[summary.categories[i].category] ??
                            summary.categories[i].category,
                        percentage: summary.categories[i].percentage,
                        amountKurus: summary.categories[i].amountKurus,
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (fuel.isNotEmpty) ...[
            SectionHeading(GarajStrings.tr.uiYakitOzeti),
            for (final f in fuel)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: PanelCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        fuelLabels[f.fuelType] ?? f.fuelType,
                        style: context.text.titleSmall,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 28,
                        runSpacing: 12,
                        children: [
                          _FuelFigure(
                            label: GarajStrings.tr.uiLitre,
                            value: GarajStrings.tr.uiL(
                              NumberFormat(
                                '#,##0.00',
                                'tr_TR',
                              ).format(f.totalLitersMilli / 1000),
                            ),
                          ),
                          _FuelFigure(
                            label: GarajStrings.tr.uiTutar,
                            value: money(f.totalKurus),
                          ),
                          if (f.averageUnitPriceKurus != null)
                            _FuelFigure(
                              label: GarajStrings.tr.uiOrtalamaLitreFiyati,
                              value: GarajStrings.tr.uiL2(
                                money(f.averageUnitPriceKurus!, decimals: true),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
          SectionHeading(GarajStrings.tr.uiIslemListesi),
          if (entries.isEmpty)
            EmptyState(
              icon: Icons.search_off_rounded,
              title: GarajStrings.tr.uiKayitBulunamadi,
              message: GarajStrings
                  .tr
                  .uiDonemVeyaFiltreyiDegistirerekTekrarBakabilirsin,
            ),
          for (final day in days.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Text(
                trUpper(DateFormat('d MMMM yyyy', 'tr_TR').format(day.key)),
                style: context.text.labelSmall?.copyWith(color: p.inkMuted),
              ),
            ),
            PanelList(
              inset: 64,
              children: day.value.map((e) => _LedgerRow(entry: e)).toList(),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _FuelFigure extends StatelessWidget {
  const _FuelFigure({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: context.text.bodySmall),
      const SizedBox(height: 2),
      Text(value, style: context.text.titleMedium?.measurement),
    ],
  );
}

class _LedgerRow extends ConsumerWidget {
  const _LedgerRow({required this.entry});
  final LedgerEntry entry;
  @override
  Widget build(BuildContext context, WidgetRef ref) => PanelRow(
    leading: ToneIcon(
      _categoryIcon(entry.category),
      color: context.palette.category(entry.category),
      size: 36,
    ),
    title: entry.title.isEmpty
        ? (categoryLabels[entry.category] ?? GarajStrings.tr.uiMasraf)
        : entry.title,
    subtitle: GarajStrings.tr.uiText3(
      dateText(entry.date),
      entry.sourceType == 'fuel'
          ? GarajStrings.tr.uiYakit
          : entry.sourceType == 'service'
          ? GarajStrings.tr.uiBakim
          : (categoryLabels[entry.category] ?? GarajStrings.tr.uiManual),
    ),
    trailing: Text(
      money(entry.amountKurus),
      style: context.text.titleSmall?.measurement,
    ),
    onTap: () => _editLedger(context, ref, entry),
  );
}
