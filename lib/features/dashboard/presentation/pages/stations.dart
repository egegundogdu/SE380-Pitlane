part of '../garage_pages.dart';

/// The vehicle's last five stations, with the date and litre price of the
/// last visit to each.
class _StationsCard extends StatelessWidget {
  const _StationsCard({required this.stations});
  final List<RecentStation> stations;
  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return PanelCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, s) in stations.take(5).indexed) ...[
            if (i > 0) const Divider(indent: 68),
            PanelRow(
              leading: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: p.raised,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  (s.station.brand.isNotEmpty
                          ? s.station.brand
                          : s.station.name)
                      .characters
                      .first
                      .toUpperCase(),
                  style: context.text.titleMedium?.copyWith(color: p.inkMuted),
                ),
              ),
              title: s.station.name,
              subtitle: GarajStrings.tr.uiL3(
                dateText(s.lastVisit),
                money(s.lastUnitPriceKurus, decimals: true),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
