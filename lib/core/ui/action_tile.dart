import 'package:material_ui/material_ui.dart';

/// A settings-style row that runs an action or opens a page.
///
/// [error] paints the subtitle in the error color (a failed backup, say);
/// [destructive] paints the icon and title in it (an action that deletes);
/// [navigates] adds a trailing chevron; a null [onTap] disables the row.
class ActionTile extends StatelessWidget {
  /// Creates a row with a leading [icon] and a [title].
  const ActionTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.error = false,
    this.destructive = false,
    this.navigates = false,
    this.onTap,
    super.key,
  });

  /// Leading icon.
  final IconData icon;

  /// Row title.
  final String title;

  /// Optional second line (wraps, never truncated).
  final String? subtitle;

  /// Paints [subtitle] with `colorScheme.error`.
  final bool error;

  /// Paints [icon] and [title] with `colorScheme.error`.
  final bool destructive;

  /// Shows a trailing chevron.
  final bool navigates;

  /// Called on tap; null disables the row.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final sub = subtitle;
    return ListTile(
      iconColor: destructive ? scheme.error : null,
      textColor: destructive ? scheme.error : null,
      leading: Icon(icon),
      title: Text(title),
      subtitle: sub == null
          ? null
          : Text(sub, style: error ? TextStyle(color: scheme.error) : null),
      trailing: navigates ? const Icon(Icons.chevron_right) : null,
      minVerticalPadding: 12,
      enabled: onTap != null,
      onTap: onTap,
    );
  }
}
