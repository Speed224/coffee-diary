import 'package:material_ui/material_ui.dart';

import 'choice_sheet.dart';
import 'help_hint.dart';

/// The one settings row: a switch for `bool`, otherwise a tile opening a choice sheet.
class SettingTile<T> extends StatelessWidget {
  /// Creates a row; [options] and [labelOf] are required unless [T] is `bool`.
  const SettingTile({
    required this.title,
    required this.value,
    required this.onChanged,
    this.labelOf,
    this.icon,
    this.subtitle,
    this.options,
    this.help,
    this.enabled = true,
    super.key,
  }) : assert(
         value is bool || (options != null && labelOf != null),
         'options and labelOf are required for non-bool values',
       );

  /// Row title.
  final String title;

  /// Optional leading icon.
  final IconData? icon;

  /// Optional second line of a `bool` row (choice rows show the value label).
  final String? subtitle;

  /// A long explanation of a `bool` row behind a "?" next to [subtitle]
  /// ([HelpHint], titled by [title]); null for none.
  final String? help;

  /// Current value.
  final T value;

  /// Values offered by the choice sheet.
  final List<T>? options;

  /// Display label of a value (unused for `bool`).
  final String Function(T)? labelOf;

  /// Called with the new value.
  final ValueChanged<T> onChanged;

  /// When false the row looks disabled and ignores taps.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final leading = icon == null ? null : Icon(icon);
    final current = value;
    if (current is bool) {
      return SwitchListTile(
        secondary: leading,
        title: Text(title),
        subtitle: help != null
            ? HelpHint(short: subtitle, title: title, body: help!)
            : subtitle == null
            ? null
            : Text(subtitle!),
        value: current,
        onChanged: enabled ? (v) => onChanged(v as T) : null,
      );
    }
    return ListTile(
      leading: leading,
      title: Text(title),
      subtitle: Text(labelOf!(value)),
      enabled: enabled,
      onTap: () async {
        final picked = await showChoiceSheet<T>(
          context: context,
          title: title,
          options: options!,
          selected: value,
          labelOf: labelOf!,
        );
        if (picked != null && picked.value != value) {
          onChanged(picked.value);
        }
      },
    );
  }
}
