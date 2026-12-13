part of '../garage_pages.dart';

Future<void> showAddMenu(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  // In landscape the content is taller than the screen; without this the
  // sheet runs up under the status bar.
  useSafeArea: true,
  // Size the sheet to its content instead of the default 9/16 height, and
  // scroll only on small screens or with large text.
  isScrollControlled: true,
  builder: (sheetContext) {
    void open(VoidCallback action) {
      Navigator.of(sheetContext).pop();
      action();
    }

    final actions = [
      (
        Icons.local_gas_station_outlined,
        GarajStrings.tr.uiYakitEkle,
        GarajStrings.tr.uiElleYakitKaydiOlustur,
        () => showFuelForm(context),
      ),
      (
        Icons.account_balance_wallet_outlined,
        GarajStrings.tr.uiMasrafEkle,
        GarajStrings.tr.uiSigortaVergiVeDigerGiderler,
        () => showExpenseForm(context),
      ),
      (
        Icons.build_outlined,
        GarajStrings.tr.uiBakimEkle,
        GarajStrings.tr.uiYapilanIslemleriVeParcalariKaydet,
        () => showServiceForm(context),
      ),
      (
        Icons.speed_outlined,
        GarajStrings.tr.uiKmGuncelle,
        GarajStrings.tr.uiGuncelGostergeBilgisiniGir,
        () => showKmForm(context),
      ),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              GarajStrings.tr.uiYeniKayit,
              style: context.text.headlineSmall,
            ),
            const SizedBox(height: 4),
            Text(
              GarajStrings.tr.uiAracinlaIlgiliHerSeyBirYerde,
              style: context.text.bodySmall,
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final grid =
                    constraints.maxWidth >= 320 &&
                    MediaQuery.textScalerOf(context).scale(1) < 1.4;
                Widget tile(
                  (IconData, String, String, VoidCallback) item, {
                  required bool compact,
                }) => PanelCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () => open(item.$4),
                  child: compact
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ToneIcon(item.$1, color: context.palette.accent),
                            const SizedBox(height: 12),
                            Text(item.$2, style: context.text.titleSmall),
                            const SizedBox(height: 2),
                            Text(
                              item.$3,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodySmall,
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            ToneIcon(item.$1, color: context.palette.accent),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.$2, style: context.text.titleSmall),
                                  Text(item.$3, style: context.text.bodySmall),
                                ],
                              ),
                            ),
                          ],
                        ),
                );
                if (!grid) {
                  return Column(
                    children: [
                      for (final item in actions)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: tile(item, compact: false),
                        ),
                    ],
                  );
                }
                return Column(
                  children: [
                    for (var row = 0; row < actions.length; row += 2)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: tile(actions[row], compact: true),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: tile(actions[row + 1], compact: true),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  },
);
