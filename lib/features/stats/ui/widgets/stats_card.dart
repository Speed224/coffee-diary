import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/tokens.dart';

/// The frame of every statistics card: title (a screen-reader header), an
/// optional subtitle (the selected bar's value), an optional [header] (chips)
/// and the [child], or [emptyHint] instead of the child when there is no data.
class StatsCard extends StatelessWidget {
  /// Creates a card; [emptyHint] replaces [child] (and [header]) when given.
  const StatsCard({
    required this.title,
    required this.child,
    this.subtitle,
    this.header,
    this.emptyHint,
    this.onTap,
    super.key,
  });

  /// Card title.
  final String title;

  /// Second line under the title.
  final String? subtitle;

  /// Controls under the subtitle, e.g. a chips field.
  final Widget? header;

  /// Content, shown unless [emptyHint] is set.
  final Widget child;

  /// A one-line hint shown instead of the content.
  final String? emptyHint;

  /// Makes the whole card tappable (ripple clipped to the card).
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final hint = emptyHint;
    final muted = theme.colorScheme.onSurfaceVariant;
    return Card(
      clipBehavior: onTap == null ? null : Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Spacing.m),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(title, style: theme.textTheme.titleMedium),
              ),
              if (subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: Spacing.xs),
                  child: Text(
                    subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: Spacing.s),
                  child: Text(
                    hint,
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                )
              else ...[
                if (header != null)
                  Padding(
                    padding: const EdgeInsets.only(top: Spacing.s),
                    child: header,
                  ),
                const SizedBox(height: Spacing.m),
                child,
              ],
            ],
          ),
        ),
      ),
    );
  }
}
