import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/ui/tokens.dart';

/// The privacy statement: [AppLocalizations.aboutPrivacyBody], one paragraph per blank line.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final paragraphs = l10n.aboutPrivacyBody.trim().split(RegExp(r'\n\s*\n'));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.aboutPrivacy)),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(Spacing.m),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final p in paragraphs)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.m),
                child: Text(p, style: Theme.of(context).textTheme.bodyLarge),
              ),
          ],
        ),
      ),
    );
  }
}
