part of '../garage_pages.dart';

class VehiclePage extends ConsumerWidget {
  const VehiclePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(garageProvider);
    final v = s.activeVehicle;
    final settings = IconButton(
      tooltip: GarajStrings.tr.uiAyarlar,
      onPressed: () => showSettings(context),
      icon: const Icon(Icons.settings_outlined),
    );
    if (v == null) {
      return _PageFrame(
        title: GarajStrings.tr.myVehicle,
        trailing: settings,
        children: const [NoVehicle()],
      );
    }
    final p = context.palette;
    final schedule = DomainRules.nextService(
      vehicle: v,
      services: s.serviceRecords,
      currentKm: s.currentKm,
      now: clock.now(),
    );
    final engine = switch (v.engineStatus) {
      'normal' => (GarajStrings.tr.uiNormal, Tone.ok),
      'needs_check' => (GarajStrings.tr.uiKontrolGerekli, Tone.warn),
      _ => (GarajStrings.tr.uiBilgiYok, Tone.neutral),
    };
    return _PageFrame(
      title: GarajStrings.tr.myVehicle,
      trailing: settings,
      children: [
        _VehicleHero(vehicle: v, currentKm: s.currentKm),
        SectionHeading(GarajStrings.tr.uiAracininDurumu),
        PanelList(
          inset: 68,
          children: [
            PanelRow(
              leading: ToneIcon(
                Icons.build_outlined,
                color: p.tone(_scheduleTone(schedule.status)),
              ),
              title: GarajStrings.tr.uiBakimDurumu2,
              subtitle: schedule.dueDate == null && schedule.dueKm == null
                  ? GarajStrings.tr.uiSonBakiminiEkleyerekTakibeBasla
                  : schedule.dueDate != null && schedule.dueKm != null
                  ? GarajStrings.tr.uiText3(
                      dateText(schedule.dueDate),
                      kmText(schedule.dueKm!),
                    )
                  : schedule.dueDate != null
                  ? dateText(schedule.dueDate)
                  : kmText(schedule.dueKm!),
              trailing: StatusPill(
                _scheduleLabel(schedule.status),
                tone: _scheduleTone(schedule.status),
              ),
              onTap: () => GoRouter.maybeOf(context)?.go('/history'),
            ),
            PanelRow(
              leading: ToneIcon(
                Icons.settings_suggest_outlined,
                color: p.tone(
                  engine.$2 == Tone.neutral ? Tone.info : engine.$2,
                ),
              ),
              title: GarajStrings.tr.uiMotorDurumu,
              subtitle: [
                v.engineStatusAt == null
                    ? GarajStrings.tr.uiHenuzGirilmedi
                    : GarajStrings.tr.uiKullaniciBeyani(
                        momentDateText(v.engineStatusAt),
                      ),
                if (v.engineStatusNote.isNotEmpty) v.engineStatusNote,
              ].join('\n'),
              trailing: StatusPill(engine.$1, tone: engine.$2),
              onTap: () => _engineStatus(context, ref, v),
            ),
            _FuelLevelRow(vehicle: v, onTap: () => _fuelLevel(context, ref, v)),
          ],
        ),
        SectionHeading(GarajStrings.tr.uiBelgelerVeHatirlatmalar),
        PanelList(
          inset: 68,
          children: [
            for (final (label, date, icon) in [
              (
                GarajStrings.tr.uiMuayene,
                v.inspectionDue,
                Icons.fact_check_outlined,
              ),
              (
                GarajStrings.tr.uiTrafikSigortasi,
                v.trafficInsuranceDue,
                Icons.shield_outlined,
              ),
              (
                GarajStrings.tr.uiKasko,
                v.cascoDue,
                Icons.verified_user_outlined,
              ),
            ])
              () {
                final days = date == null ? null : DomainRules.daysUntil(date);
                final tone = days == null ? Tone.neutral : _deadlineTone(days);
                return PanelRow(
                  leading: ToneIcon(
                    icon,
                    color: tone == Tone.neutral ? p.inkMuted : p.tone(tone),
                  ),
                  title: label,
                  subtitle: date == null
                      ? GarajStrings.tr.uiTarihEkle
                      : dateText(date),
                  trailing: days == null
                      ? Icon(Icons.add_rounded, color: p.accent)
                      : StatusPill(_deadlineText(days), tone: tone),
                  onTap: () => showVehicleForm(context, vehicle: v),
                );
              }(),
            // One accessible control: the row's words label the switch.
            MergeSemantics(
              child: PanelRow(
                leading: ToneIcon(
                  Icons.notifications_active_outlined,
                  color: v.remindersEnabled ? p.accent : p.inkMuted,
                ),
                title: GarajStrings.tr.uiServisHatirlaticilari,
                subtitle: GarajStrings.tr.uiKmGunOnce(
                  (v.remindKmBefore).toString(),
                  (v.remindDaysBefore).toString(),
                ),
                trailing: Switch.adaptive(
                  value: v.remindersEnabled,
                  onChanged: (on) => _run(
                    context,
                    () => ref
                        .read(garageProvider.notifier)
                        .changeVehicle(
                          v.id,
                          (current) => current.copyWith(remindersEnabled: on),
                        ),
                  ),
                ),
                onTap: () => _run(
                  context,
                  () => ref
                      .read(garageProvider.notifier)
                      .changeVehicle(
                        v.id,
                        (current) => current.copyWith(
                          remindersEnabled: !v.remindersEnabled,
                        ),
                      ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _showOdometer(context),
          icon: const Icon(Icons.speed_outlined, size: 18),
          label: Text(GarajStrings.tr.uiKilometreKayitlariVeDuzeltme),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () => showVehicleForm(context),
          icon: const Icon(Icons.add_rounded),
          label: Text(GarajStrings.tr.uiBaskaBirAracEkle),
        ),
      ],
    );
  }
}

class _VehicleHero extends ConsumerWidget {
  const _VehicleHero({required this.vehicle, required this.currentKm});
  final Vehicle vehicle;
  final int currentKm;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final v = vehicle;
    final picture = v.photoPath == null
        ? null
        : FutureBuilder<Uint8List?>(
            future: ref.read(garageProvider.notifier).vehiclePhotoBytes(v),
            // While loading, offline or after a failed download the
            // silhouette keeps the card from going blank.
            builder: (context, snapshot) => snapshot.data == null
                ? const CarIllustration(height: 112)
                : Image.memory(
                    snapshot.data!,
                    height: 190,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    semanticLabel: GarajStrings.tr.uiAracFotografi(
                      v.brand,
                      v.model,
                    ),
                    errorBuilder: (_, _, _) =>
                        const CarIllustration(height: 112),
                  ),
          );
    final fuelTypes = v.fuelTypes
        .map((t) => fuelLabels[DomainRules.canonicalFuelType(t)] ?? t)
        .join(' + ');
    return PanelCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Stack(
            children: [
              Container(
                height: 190,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [p.raised, p.surface],
                  ),
                ),
                alignment: Alignment.center,
                child: picture ?? const CarIllustration(height: 112),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton.filledTonal(
                  tooltip: GarajStrings.tr.uiAracFotografiEkle,
                  style: IconButton.styleFrom(
                    backgroundColor: p.surface.withValues(alpha: .9),
                    foregroundColor: p.ink,
                  ),
                  onPressed: () => _run(
                    context,
                    () => ref.read(garageProvider.notifier).pickVehiclePhoto(),
                  ),
                  icon: const Icon(Icons.add_a_photo_outlined, size: 20),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      GarajStrings.tr.uiText2(v.brand, v.model),
                      style: context.text.headlineSmall,
                    ),
                    PlateBadge(v.plate),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  GarajStrings.tr.uiText3(
                    '${v.year}',
                    v.engine.isEmpty
                        ? GarajStrings.tr.uiMotorBilgisiEklenmedi
                        : v.engine,
                  ),
                  style: context.text.bodyMedium?.copyWith(color: p.inkMuted),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    _Spec(
                      label: GarajStrings.tr.uiKilometre,
                      value: kmText(currentKm),
                    ),
                    _Spec(label: GarajStrings.tr.uiYakitTuru, value: fuelTypes),
                    if (v.color.isNotEmpty)
                      _Spec(label: GarajStrings.tr.uiRenk, value: v.color),
                  ],
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => showVehicleForm(context, vehicle: v),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(GarajStrings.tr.uiAracBilgileriniDuzenle),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Spec extends StatelessWidget {
  const _Spec({required this.label, required this.value});
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: context.palette.raised,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: context.text.bodySmall),
        const SizedBox(height: 2),
        Text(value, style: context.text.titleSmall?.measurement),
      ],
    ),
  );
}

class _FuelLevelRow extends StatelessWidget {
  const _FuelLevelRow({required this.vehicle, required this.onTap});
  final Vehicle vehicle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final level = vehicle.fuelLevelPct;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            ToneIcon(Icons.local_gas_station_outlined, color: p.accent),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          GarajStrings.tr.uiYakitSeviyesi,
                          style: context.text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        level == null
                            ? GarajStrings.tr.uiText11
                            : GarajStrings.tr.uiText5('$level'),
                        style: context.text.titleMedium?.measurement,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TickMeter(
                    progress: (level ?? 0) / 100,
                    color: p.accent,
                    height: 14,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    vehicle.fuelLevelAt == null
                        ? GarajStrings
                              .tr
                              .uiGostergePanelindekiAnaYakitSeviyesiniGir
                        : GarajStrings.tr.uiGostergePanelindekiAnaYakitBeyan(
                            momentDateText(vehicle.fuelLevelAt),
                          ),
                    style: context.text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _engineStatus(
  BuildContext context,
  WidgetRef ref,
  Vehicle v,
) async {
  // Open on a declaration still waiting in the queue, if there is one.
  final current = ref.read(garageProvider.notifier).latest(v);
  String value = current.engineStatus;
  final note = TextEditingController(text: current.engineStatusNote);
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(GarajStrings.tr.uiMotorDurumu),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                GarajStrings.tr.uiBuBilgiSeninBeyanindirUygulamaMotor,
                style: context.text.bodySmall,
              ),
              const SizedBox(height: 16),
              RadioGroup<String>(
                groupValue: value,
                onChanged: (s) {
                  if (s != null) set(() => value = s);
                },
                child: Column(
                  children:
                      {
                            'unknown': GarajStrings.tr.uiBilgiYok,
                            'normal': GarajStrings.tr.uiNormal,
                            'needs_check': GarajStrings.tr.uiKontrolGerekli,
                          }.entries
                          .map(
                            (e) => RadioListTile<String>(
                              value: e.key,
                              title: Text(e.value),
                              contentPadding: EdgeInsets.zero,
                            ),
                          )
                          .toList(),
                ),
              ),
              TextField(
                controller: note,
                decoration: InputDecoration(labelText: GarajStrings.tr.uiNot),
                maxLines: 2,
                inputFormatters: [
                  LengthLimitingTextInputFormatter(DomainRules.maxDetailLength),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(GarajStrings.tr.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(GarajStrings.tr.save),
          ),
        ],
      ),
    ),
  );
  if (yes == true && context.mounted) {
    await _run(
      context,
      () => ref
          .read(garageProvider.notifier)
          .changeVehicle(
            v.id,
            (current) => current.copyWith(
              engineStatus: value,
              engineStatusAt: clock.now(),
              engineStatusNote: note.text.trim(),
            ),
          ),
    );
  }
  note.dispose();
}

Future<void> _fuelLevel(BuildContext context, WidgetRef ref, Vehicle v) async {
  final current = ref.read(garageProvider.notifier).latest(v);
  double level = (current.fuelLevelPct ?? 50).toDouble();
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(GarajStrings.tr.uiYakitSeviyesi),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              GarajStrings.tr.uiText5((level.round()).toString()),
              style: context.text.displayMedium?.copyWith(
                color: context.palette.accent,
              ),
            ),
            Slider(
              value: level,
              min: 0,
              max: 100,
              divisions: 20,
              onChanged: (d) => set(() => level = d),
            ),
            Text(
              GarajStrings.tr.uiGostergePanelindekiAnaYakitSeviyesiniGir,
              style: context.text.bodySmall,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(GarajStrings.tr.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(GarajStrings.tr.save),
          ),
        ],
      ),
    ),
  );
  if (yes == true && context.mounted) {
    await _run(
      context,
      () => ref
          .read(garageProvider.notifier)
          .changeVehicle(
            v.id,
            (current) => current.copyWith(
              fuelLevelPct: level.round(),
              fuelLevelAt: clock.now(),
            ),
          ),
    );
  }
}

Future<void> _showOdometer(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const _OdometerPage()));

class _OdometerPage extends ConsumerWidget {
  const _OdometerPage();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = ref.watch(garageProvider);
    final rows = DomainRules.odometerLog(
      manual: s.readings,
      fuel: s.fuelEntries,
      services: s.serviceRecords,
      vehicleId: s.activeVehicle?.id,
    ).toList()..sort((a, b) => b.readOn.compareTo(a.readOn));
    return Scaffold(
      appBar: AppBar(title: Text(GarajStrings.tr.uiKilometreKayitlari)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          InfoNote(GarajStrings.tr.uiYakitVeBakimOkumalariniKendiKaydinda),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => showKmForm(context),
            icon: const Icon(Icons.add_rounded),
            label: Text(GarajStrings.tr.uiYeniOkumaEkle),
          ),
          const SizedBox(height: 16),
          if (rows.isNotEmpty)
            PanelList(
              inset: 68,
              children: [
                for (final r in rows)
                  PanelRow(
                    leading: ToneIcon(
                      r.sourceType == 'fuel'
                          ? Icons.local_gas_station_outlined
                          : r.sourceType == 'service'
                          ? Icons.build_outlined
                          : Icons.speed_outlined,
                      color: p.accent,
                    ),
                    title: kmText(r.km),
                    titleStyle: context.text.titleSmall?.measurement,
                    subtitle: GarajStrings.tr.uiText3(
                      dateText(r.readOn),
                      r.sourceType == 'fuel'
                          ? GarajStrings.tr.uiYakit
                          : r.sourceType == 'service'
                          ? GarajStrings.tr.uiBakim
                          : GarajStrings.tr.uiManual,
                    ),
                    onTap: () {
                      if (r.sourceType == 'fuel') {
                        final f = s.fuelEntries
                            .where((f) => f.id == r.sourceId)
                            .firstOrNull;
                        if (f != null) showFuelForm(context, entry: f);
                      } else if (r.sourceType == 'service') {
                        final x = s.serviceRecords
                            .where((f) => f.id == r.sourceId)
                            .firstOrNull;
                        if (x != null) showServiceForm(context, record: x);
                      }
                    },
                    trailing:
                        r.sourceType == 'manual' || r.sourceType == 'onboarding'
                        ? IconButton(
                            tooltip: GarajStrings.tr.uiManuelOkumayiSil,
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: p.inkMuted,
                            ),
                            onPressed: () async {
                              if (await confirmDelete(context) &&
                                  context.mounted) {
                                await _run(
                                  context,
                                  () => ref
                                      .read(garageProvider.notifier)
                                      .deleteRecord('reading', r.id),
                                );
                              }
                            },
                          )
                        : Icon(Icons.chevron_right_rounded, color: p.inkMuted),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
