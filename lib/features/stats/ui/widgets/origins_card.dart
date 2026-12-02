import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/router.dart';
import '../../../../core/catalog/catalog_labels.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/tokens.dart';
import '../../data/origin_stats.dart';
import '../keep_last.dart';
import '../map/origins_map.dart';
import '../origin_rows.dart';
import '../stats_providers.dart';
import 'stats_card.dart';

/// The Stats tab's "Origins" card: a static map, the top three countries and
/// "Open map"; the whole card opens the map page.
class OriginsCard extends ConsumerStatefulWidget {
  /// Creates the card for [query].
  const OriginsCard({required this.query, super.key});

  /// The chosen period's range and filters.
  final StatsQuery query;

  @override
  ConsumerState<OriginsCard> createState() => _OriginsCardState();
}

class _OriginsCardState extends ConsumerState<OriginsCard> {
  final _rows = KeepLast<OriginRows, StatsQuery>();

  @override
  Widget build(BuildContext context) {
    final query = widget.query;
    final l10n = context.l10n;
    final map = ref.watch(worldMapProvider);
    final (:rows, :items) = watchOriginRows(
      ref,
      l10n,
      query.range,
      filter: query.filter,
    );
    if (map.hasError || rows.hasError) {
      return StatsCard(
        title: l10n.mapTitle,
        emptyHint: l10n.commonLoadError,
        child: const SizedBox.shrink(),
      );
    }
    final data = _rows(rows, query);
    final world = map.value;
    if (data == null || world == null) {
      return StatsCard(
        title: l10n.mapTitle,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    String name(String key) => catalogLabel(l10n, items[key]!);
    final top = [
      for (final r in data.countries.take(3))
        l10n.mapTopItem(name(r.key!), r.brews),
    ].join(' · ');
    final empty = data.countries.isEmpty && data.custom.isEmpty;
    void open() => context.push(AppRoutes.statsOrigins);
    return Semantics(
      button: true,
      label: empty ? null : l10n.mapPreviewSemantics(top),
      excludeSemantics: !empty,
      onTap: open,
      child: StatsCard(
        onTap: open,
        title: l10n.mapTitle,
        emptyHint: empty ? l10n.mapNoOrigins : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: Spacing.s),
            OriginsMap(
              map: world,
              shades: data.shades(MapMetric.brews),
              semanticLabel: (iso) => iso,
            ),
            const SizedBox(height: Spacing.s),
            if (top.isNotEmpty) Text(top),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(onPressed: open, child: Text(l10n.mapOpen)),
            ),
          ],
        ),
      ),
    );
  }
}
