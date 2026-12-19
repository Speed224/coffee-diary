import 'package:material_ui/material_ui.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/charts/chart_style.dart';
import '../../../../core/ui/tokens.dart';

/// One summary figure: a [value] with a [label] caption and an optional
/// [detail] line (e.g. "12 rated").
class SummaryTile {
  /// Creates a tile; texts are already localized.
  const SummaryTile({required this.label, required this.value, this.detail});

  /// Caption ("Brews").
  final String label;

  /// Big figure ("42").
  final String value;

  /// Small line under the caption.
  final String? detail;
}

/// Summary figures in two columns, equal height per row; each tile reads as
/// one screen-reader node ("Brews: 42"). A lone last tile takes one column.
class SummaryTiles extends StatelessWidget {
  /// Creates the grid.
  const SummaryTiles({required this.tiles, super.key});

  /// The tiles, in reading order.
  final List<SummaryTile> tiles;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += 2) {
      final second = i + 1 < tiles.length ? tiles[i + 1] : null;
      if (rows.isNotEmpty) rows.add(const SizedBox(height: Spacing.s));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _Tile(tiles[i])),
              const SizedBox(width: Spacing.s),
              Expanded(
                child: second == null ? const SizedBox.shrink() : _Tile(second),
              ),
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.tile);

  final SummaryTile tile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = ChartStyle.of(context);
    final detail = tile.detail;
    final spoken = detail == null ? tile.value : '${tile.value}, $detail';
    final caption = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: context.l10n.statsTileSemantics(tile.label, spoken),
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  tile.value,
                  maxLines: 1,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontFeatures: style.label.fontFeatures,
                  ),
                ),
              ),
              Text(tile.label, style: caption),
              if (detail != null) Text(detail, style: caption),
            ],
          ),
        ),
      ),
    );
  }
}
