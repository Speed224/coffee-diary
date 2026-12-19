import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/dial_in.dart';
import '../../../../core/equipment/brew_field.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/handed.dart';
import '../../../../core/ui/icon_action_button.dart';
import '../../../../core/ui/status_chip.dart';
import '../../../../core/ui/tokens.dart';
import 'suggestion_text.dart';

/// The one thing to change for the next brew: the headline in words, the dial
/// values on a small second line, why, how sure, and "Brew it like this"
/// (DI23). "How was it?" shows only while the newest trial is not rated.
class SuggestionCard extends StatelessWidget {
  /// Creates the card.
  const SuggestionCard({
    required this.suggestion,
    required this.onBrewAgain,
    this.onTaste,
    this.scale,
    this.basis = RatioBasis.water,
    this.roastLabel,
    super.key,
  });

  /// What the engine proposes.
  final Suggestion suggestion;

  /// "Brew it like this": the form with the change applied.
  final VoidCallback onBrewAgain;

  /// "How was it?"; null hides the button.
  final VoidCallback? onTaste;

  /// The newest trial's grinder scale, for the grinder name and the clicks.
  final GrinderScale? scale;

  /// What the method's ratio is computed from.
  final RatioBasis basis;

  /// The roast's name, for the temperature reason.
  final String? roastLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final locale = Localizations.localeOf(context).toString();
    final theme = Theme.of(context);
    final s = suggestion;
    final dial = suggestionDialLine(
      l10n,
      locale,
      s,
      scale: scale,
      basis: basis,
    );
    final (tone, level) = switch (s.confidence) {
      Confidence.high => (StatusTone.positive, 'high'),
      Confidence.medium => (StatusTone.secondary, 'medium'),
      Confidence.low => (StatusTone.neutral, 'low'),
    };
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Spacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Spacing.s,
          children: [
            Text(
              l10n.suggestNextBrew,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              suggestionHeadline(
                l10n,
                s,
                grinderName: scale?.name,
                basis: basis,
              ),
              style: theme.textTheme.titleMedium,
            ),
            if (dial != null)
              Text(
                dial,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            Text(
              l10n.suggestWhy(
                suggestionWhy(l10n, locale, s, roastLabel: roastLabel),
              ),
              style: theme.textTheme.bodyMedium,
            ),
            for (final note in suggestionNotes(l10n, locale, s))
              Text(note, style: theme.textTheme.bodySmall),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: StatusChip(
                label: l10n.suggestConfidence(level),
                tone: tone,
              ),
            ),
            HandedButtonBar(
              primary: FilledButton.icon(
                icon: const Icon(brewAgainIcon),
                label: Text(l10n.suggestBrewThisWay),
                onPressed: onBrewAgain,
              ),
              secondary: onTaste == null
                  ? const SizedBox.shrink()
                  : TextButton(
                      onPressed: onTaste,
                      child: Text(l10n.quickTasteTitle),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
