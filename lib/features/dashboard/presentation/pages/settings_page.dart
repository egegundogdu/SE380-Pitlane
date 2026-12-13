part of '../garage_pages.dart';

Future<void> showSettings(BuildContext context) =>
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const _SettingsPage()));

class _SettingsPage extends ConsumerWidget {
  const _SettingsPage();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = ref.watch(garageProvider);
    final mode = ref.watch(themeModeProvider);
    return Scaffold(
      appBar: AppBar(title: Text(GarajStrings.tr.uiAyarlar)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          PanelCard(
            child: Row(
              children: [
                ToneIcon(Icons.garage_outlined, color: p.accent, size: 48),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        GarajStrings.tr.appName,
                        style: context.text.titleLarge,
                      ),
                      Text(
                        GarajStrings.tr.uiAracinlaIlgiliHerSeyTekYerde,
                        style: context.text.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SectionHeading(GarajStrings.tr.uiHesapVeEsitleme),
          PanelList(
            inset: 68,
            children: [
              PanelRow(
                leading: ToneIcon(Icons.cloud_outlined, color: p.accent),
                title: GarajStrings.tr.uiSonEsitleme,
                subtitle: s.lastSync == null
                    ? GarajStrings.tr.uiHenuzEsitlenmedi
                    : DateFormat(
                        'd MMM yyyy HH:mm',
                        'tr_TR',
                      ).format(s.lastSync!),
                trailing: IconButton(
                  tooltip: GarajStrings.tr.uiYenile,
                  onPressed: () => _run(
                    context,
                    () => ref.read(garageProvider.notifier).refresh(),
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ),
              PanelRow(
                leading: ToneIcon(
                  Icons.schedule_rounded,
                  color: s.pendingCount > 0 ? p.warn : p.inkMuted,
                ),
                title: GarajStrings.tr.uiBekleyenKayitlar(
                  (s.pendingCount).toString(),
                ),
                subtitle: GarajStrings.tr.uiBaglantidaOtomatikTekrarDenenir,
                trailing: IconButton(
                  tooltip: GarajStrings.tr.uiSimdiTekrarDene,
                  onPressed: () => _run(
                    context,
                    () => ref.read(garageProvider.notifier).retryPending(),
                  ),
                  icon: const Icon(Icons.sync_rounded),
                ),
              ),
            ],
          ),
          if (s.error != null) ...[
            const SizedBox(height: 12),
            InfoNote(
              s.error!,
              icon: Icons.error_outline_rounded,
              tone: Tone.danger,
            ),
          ],
          if (s.pendingOperations.isNotEmpty) ...[
            const SizedBox(height: 12),
            PanelList(
              inset: 68,
              children: [
                for (final operation in s.pendingOperations)
                  PanelRow(
                    leading: ToneIcon(
                      operation['conflict'] == true
                          ? Icons.sync_problem_rounded
                          : Icons.schedule_rounded,
                      color: operation['conflict'] == true
                          ? p.warn
                          : p.inkMuted,
                    ),
                    title: operation['conflict'] == true
                        ? GarajStrings.tr.uiKayitKontrolGerektiriyor
                        : GarajStrings.tr.uiGonderilmeyiBekliyor,
                    subtitle:
                        operation['error'] as String? ??
                        GarajStrings
                            .tr
                            .uiBaglantiKuruldugundaOtomatikGonderilir,
                    trailing: Icon(
                      Icons.chevron_right_rounded,
                      color: p.inkMuted,
                    ),
                    onTap: () => _pendingOperation(context, ref, operation),
                  ),
              ],
            ),
          ],
          SectionHeading(GarajStrings.tr.uiGorunum),
          PanelCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SegmentedButton<ThemeMode>(
                  segments: [
                    ButtonSegment(
                      value: ThemeMode.system,
                      icon: const Icon(Icons.brightness_auto_outlined),
                      label: Text(GarajStrings.tr.uiSistem),
                    ),
                    ButtonSegment(
                      value: ThemeMode.light,
                      icon: const Icon(Icons.light_mode_outlined),
                      label: Text(GarajStrings.tr.uiAcik),
                    ),
                    ButtonSegment(
                      value: ThemeMode.dark,
                      icon: const Icon(Icons.dark_mode_outlined),
                      label: Text(GarajStrings.tr.uiKoyu),
                    ),
                  ],
                  selected: {mode},
                  showSelectedIcon: false,
                  onSelectionChanged: (v) =>
                      ref.read(themeModeProvider.notifier).select(v.first),
                ),
                const SizedBox(height: 10),
                Text(
                  GarajStrings.tr.uiGorunumAciklama,
                  style: context.text.bodySmall,
                ),
              ],
            ),
          ),
          if (s.activeVehicle != null) ...[
            SectionHeading(GarajStrings.tr.uiBildirimler),
            PanelList(
              inset: 68,
              children: [
                PanelRow(
                  leading: ToneIcon(
                    Icons.notifications_none_rounded,
                    color: p.accent,
                  ),
                  title: GarajStrings.tr.uiBildirimEsikleri,
                  subtitle: GarajStrings.tr.uiKmGun(
                    (s.activeVehicle!.remindKmBefore).toString(),
                    (s.activeVehicle!.remindDaysBefore).toString(),
                  ),
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: p.inkMuted,
                  ),
                  onTap: () =>
                      _notificationThresholds(context, ref, s.activeVehicle!),
                ),
              ],
            ),
          ],
          SectionHeading(GarajStrings.tr.uiHakkinda),
          PanelList(
            inset: 68,
            children: [
              PanelRow(
                leading: ToneIcon(Icons.language_rounded, color: p.inkMuted),
                title: GarajStrings.tr.uiDil,
                trailing: Text(
                  GarajStrings.tr.uiTurkce,
                  style: context.text.bodySmall,
                ),
              ),
              PanelRow(
                leading: ToneIcon(Icons.article_outlined, color: p.inkMuted),
                title: GarajStrings.tr.uiLicenses,
                trailing: Icon(Icons.chevron_right_rounded, color: p.inkMuted),
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: GarajStrings.tr.appName,
                  applicationVersion: '0.1.0',
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          OutlinedButton.icon(
            onPressed: () async {
              final yes = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: Text(GarajStrings.tr.uiCikisYapilsinMi),
                  content: Text(
                    GarajStrings.tr.uiBuHesabaAitYerelKayitlaraYeniden,
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: Text(GarajStrings.tr.cancel),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: Text(GarajStrings.tr.uiCikisYap),
                    ),
                  ],
                ),
              );
              if (yes == true && context.mounted) {
                await _run(
                  context,
                  () => ref.read(garageProvider.notifier).signOut(),
                );
                if (context.mounted) Navigator.pop(context);
              }
            },
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: Text(GarajStrings.tr.uiCikisYap),
          ),
          const SizedBox(height: 8),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: p.danger),
            onPressed: () async {
              final yes = await confirmDelete(
                context,
                title: GarajStrings.tr.uiHesabinVeVerilerinSilinsinMi,
                message: GarajStrings
                    .tr
                    .uiBuluttakiAraclarinKayitlarinVeBelgelerinSilinmesi,
              );
              if (yes && context.mounted) {
                await _run(
                  context,
                  () => ref
                      .read(garageProvider.notifier)
                      .requestAccountDeletion(),
                );
              }
            },
            child: Text(GarajStrings.tr.uiHesabimiSil),
          ),
          const SizedBox(height: 16),
          Text(
            GarajStrings.tr.uiGaraj100,
            textAlign: TextAlign.center,
            style: context.text.bodySmall,
          ),
        ],
      ),
    );
  }
}

Future<void> _notificationThresholds(
  BuildContext context,
  WidgetRef ref,
  Vehicle v,
) async {
  final current = ref.read(garageProvider.notifier).latest(v);
  final km = TextEditingController(text: '${current.remindKmBefore}'),
      days = TextEditingController(text: '${current.remindDaysBefore}');
  final yes = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(GarajStrings.tr.uiBakimHatirlatmaEsikleri),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: km,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: GarajStrings.tr.uiKacKmOnce,
              suffixText: GarajStrings.tr.uiKm2,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: days,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: GarajStrings.tr.uiKacGunOnce,
              suffixText: GarajStrings.tr.uiGun2,
            ),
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
  );
  if (yes == true && context.mounted) {
    final k = parseTurkishInteger(km.text), d = parseTurkishInteger(days.text);
    if (k == null || d == null || d > DomainRules.maxRemindDaysBefore) {
      notify(context, GarajStrings.tr.uiGecerliEsiklerGirin);
    } else {
      await _run(
        context,
        () => ref
            .read(garageProvider.notifier)
            .changeVehicle(
              v.id,
              (current) =>
                  current.copyWith(remindKmBefore: k, remindDaysBefore: d),
            ),
      );
    }
  }
  km.dispose();
  days.dispose();
}

Future<void> _pendingOperation(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> operation,
) async {
  // Only a version conflict is "changed on another device". Operations set
  // aside before reasons were recorded were all treated as conflicts.
  final reason = operation['conflict'] == true
      ? operation['reason'] as String? ?? 'version'
      : null;
  final choice = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(switch (reason) {
        'version' => GarajStrings.tr.uiBuKayitBaskaBirCihazdaDegismis,
        'rejected' => GarajStrings.tr.uiKayitSunucudaKabulEdilmedi,
        'local' => GarajStrings.tr.uiKayitGonderilemedi,
        'stale' => GarajStrings.tr.uiUzunSuredirBekleyenKayit,
        _ => GarajStrings.tr.uiBekleyenKayit,
      }),
      content: Text(
        operation['sending'] == true
            ? GarajStrings.tr.uiKayitSuAnGonderiliyor
            : operation['error'] as String? ??
                  GarajStrings.tr.uiBuKayitHenuzBulutaGonderilmediBaglanti,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, 'cancel'),
          child: Text(GarajStrings.tr.uiKapat),
        ),
        // A record already on its way cannot be taken back.
        if (operation['sending'] != true)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: c.palette.danger),
            onPressed: () => Navigator.pop(c, 'discard'),
            child: Text(GarajStrings.tr.uiBekleyenIslemiKaldir),
          ),
        if (operation['sending'] == true)
          const SizedBox.shrink()
        else if (reason == 'stale')
          FilledButton(
            onPressed: () => Navigator.pop(c, 'apply'),
            child: Text(GarajStrings.tr.uiYineDeGonder),
          )
        else if (reason == 'version') ...[
          TextButton(
            onPressed: () => Navigator.pop(c, 'refresh'),
            child: Text(GarajStrings.tr.uiSonHLiGetir),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 'apply'),
            child: Text(GarajStrings.tr.uiBenimkiniYineDeUygula),
          ),
        ] else if (reason != null)
          // Sent again with the server's current version, after the user
          // fixed what was refused (or the other record that clashed).
          FilledButton(
            onPressed: () => Navigator.pop(c, 'apply'),
            child: Text(GarajStrings.tr.uiTekrarDene),
          )
        else
          FilledButton(
            onPressed: () => Navigator.pop(c, 'retry'),
            child: Text(GarajStrings.tr.uiTekrarDene),
          ),
      ],
    ),
  );
  if (!context.mounted) return;
  final id = operation['operationId'] as String;
  if (choice == 'discard') {
    final yes = await confirmDelete(
      context,
      title: GarajStrings.tr.uiBekleyenIslemKaldirilsinMi,
      message: GarajStrings.tr.uiHenuzGonderilmemisBuDegisiklikSilinirBuluttaki,
    );
    if (yes && context.mounted) {
      await _run(
        context,
        () => ref.read(garageProvider.notifier).discardPending(id),
      );
    }
  } else if (choice == 'refresh') {
    await _run(context, () => ref.read(garageProvider.notifier).refresh());
  } else if (choice == 'apply') {
    await _run(
      context,
      () => ref.read(garageProvider.notifier).retryConflict(id),
    );
  } else if (choice == 'retry') {
    await _run(context, () => ref.read(garageProvider.notifier).retryPending());
  }
}
