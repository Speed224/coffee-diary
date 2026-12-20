import 'package:material_ui/material_ui.dart';

import '../../../../core/brew/dial_in_config.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/ui/help_hint.dart';
import '../../../../core/ui/section_header.dart';

/// The "?" content: how suggestions work, how sure they are and the studies
/// behind them (author, year, journal; DI28).
class SuggestionsHelp extends StatelessWidget {
  /// Creates the sheet content.
  const SuggestionsHelp({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return HelpSheet(
      title: l10n.suggestHelpTitle,
      children: [
        Text(l10n.suggestHelpHow),
        Text(l10n.suggestHelpStyles),
        Text(l10n.suggestHelpPersonal),
        Text(l10n.suggestHelpConfidence),
        Text(l10n.suggestHelpLimits),
        SectionHeader(l10n.suggestHelpStudies),
        for (final study in dialInStudies)
          Text(study, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
