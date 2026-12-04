import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/ui/record_actions.dart';
import '../../../../core/ui/tokens.dart';

/// One row of a bag's history (R17): a brew or a removal, the kind only
/// supplies the data. [leading] is the kind's icon, [title] its text, [at] the
/// moment (shown local, date and time); [onTap] opens the record; [actions]
/// are its menu (three dots and long press, like every record).
class BagHistoryTile extends StatelessWidget {
  /// Creates the row.
  const BagHistoryTile({
    required this.leading,
    required this.title,
    required this.at,
    this.onTap,
    this.actions = const [],
    super.key,
  });

  /// The kind's icon.
  final Widget leading;

  /// What happened, e.g. "V60 · 18 g" or "Removed 18 g · Gave it away".
  final String title;

  /// When it happened (UTC or local; shown local).
  final DateTime at;

  /// Opens the record; null for a row that only informs.
  final VoidCallback? onTap;

  /// The record's menu; none hides the three dots.
  final List<EntityAction> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final locale = Localizations.localeOf(context).toString();
    return RecordActions(
      actions: actions,
      child: ListTile(
        minVerticalPadding: Spacing.s,
        leading: IconTheme.merge(
          data: IconThemeData(color: theme.colorScheme.onSurfaceVariant),
          child: leading,
        ),
        title: Text(title),
        subtitle: Text(DateFormat.yMMMd(locale).add_Hm().format(at.toLocal())),
        trailing: actions.isEmpty
            ? null
            : RecordActionsButton(actions: actions),
        onTap: onTap,
      ),
    );
  }
}
