import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'safe_bottom.dart';
import 'tokens.dart';

/// The small "?" that opens an explanation (owner, round 5): one look for
/// every explanation, from [HelpHint] to the water judgement.
class HelpButton extends StatelessWidget {
  /// Opens the explanation with [onPressed]; [tooltip] names it.
  const HelpButton({required this.tooltip, required this.onPressed, super.key});

  /// Tooltip and semantic name ("More info", "How is this judged?").
  final String tooltip;

  /// Opens the explanation.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: const Icon(Icons.help_outline),
    tooltip: tooltip,
    onPressed: onPressed,
  );
}

/// A long explanation kept behind a "?" (owner, round 7): the [short] line
/// stays visible (muted) when it is useful, the "?" opens [title] and [body]
/// in a [HelpSheet].
class HelpHint extends StatelessWidget {
  /// Shows [short] (if any) and the "?".
  const HelpHint({
    required this.title,
    required this.body,
    this.short,
    super.key,
  });

  /// The line that stays visible; null shows the "?" alone.
  final String? short;

  /// The sheet's title.
  final String title;

  /// The full explanation.
  final String body;

  @override
  Widget build(BuildContext context) {
    final short = this.short;
    final button = HelpButton(
      tooltip: context.l10n.helpMoreInfo,
      onPressed: () => showSafeSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (_) => HelpSheet(title: title, children: [Text(body)]),
      ),
    );
    return Row(
      children: [
        if (short == null)
          const Spacer()
        else
          Expanded(
            child: Text(
              short,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        button,
      ],
    );
  }
}

/// The content of an explanation sheet: a [title] over [children], scrolling.
class HelpSheet extends StatelessWidget {
  /// Creates the content.
  const HelpSheet({required this.title, required this.children, super.key});

  /// The sheet's title.
  final String title;

  /// The explanation, `Spacing.s` apart (body text by default).
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Spacing.m, 0, Spacing.m, Spacing.m),
      child: DefaultTextStyle.merge(
        style: text.bodyMedium,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.s,
          children: [
            Text(title, style: text.titleLarge),
            ...children,
          ],
        ),
      ),
    );
  }
}
