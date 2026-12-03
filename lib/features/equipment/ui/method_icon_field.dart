import 'package:material_ui/material_ui.dart';

import '../../../core/equipment/method_icon.dart';
import '../../../core/equipment/method_icon_view.dart';
import '../../../core/equipment/method_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/ui/picker_field.dart';
import '../../../core/ui/safe_bottom.dart';
import '../../../core/ui/tokens.dart';

/// The method form's icon field (ADR-0048): the current icon and its name; a
/// tap opens [showMethodIconSheet].
class MethodIconField extends StatelessWidget {
  /// Shows [value]; [onChanged] gets a different pick.
  const MethodIconField({
    required this.value,
    required this.onChanged,
    super.key,
  });

  /// The current icon.
  final MethodIconValue value;

  /// Called after the sheet closes with another icon.
  final ValueChanged<MethodIconValue> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PickerField(
      label: l10n.methodIcon,
      prefix: Center(widthFactor: 1, child: MethodIconView(value)),
      value: methodIconValueLabel(l10n, value),
      onTap: () async {
        final picked = await showMethodIconSheet(context, value);
        if (picked != value) onChanged(picked);
      },
    );
  }
}

/// Lets the user pick a library icon or type one emoji; returns the pick, or
/// [current] when nothing valid was chosen.
///
/// No OK button (owner decisions): tapping an icon picks it and closes the
/// sheet; a valid emoji applies live and the sheet closes on dismiss or Done.
Future<MethodIconValue> showMethodIconSheet(
  BuildContext context,
  MethodIconValue current,
) async {
  final picked = _Picked(current);
  await showSafeSheet<void>(
    context: context,
    builder: (_) => _MethodIconSheet(picked),
  );
  return picked.value;
}

/// The sheet's choice, written on every change.
class _Picked {
  _Picked(this.initial) : value = initial;
  final MethodIconValue initial;
  MethodIconValue value;
}

class _MethodIconSheet extends StatefulWidget {
  const _MethodIconSheet(this.picked);

  final _Picked picked;

  @override
  State<_MethodIconSheet> createState() => _MethodIconSheetState();
}

class _MethodIconSheetState extends State<_MethodIconSheet> {
  late final _emoji = TextEditingController(
    text: switch (widget.picked.initial) {
      MethodEmoji(:final emoji) => emoji,
      MethodIcon() => '',
    },
  );
  bool _invalid = false;

  @override
  void dispose() {
    _emoji.dispose();
    super.dispose();
  }

  /// A valid emoji is the pick; anything else restores the initial icon.
  void _typed(String text) {
    final emoji = MethodEmoji.tryParse(text);
    setState(() {
      _invalid = emoji == null && text.trim().isNotEmpty;
      widget.picked.value = emoji ?? widget.picked.initial;
    });
  }

  void _pick(MethodIcon icon) {
    widget.picked.value = icon;
    Navigator.of(context).pop();
  }

  Widget _icon(BuildContext context, MethodIcon icon) {
    final selected = widget.picked.value == icon;
    final glyph = MethodIconView(icon);
    final tooltip = methodIconLabel(context.l10n, icon);
    return Semantics(
      selected: selected,
      child: selected
          ? IconButton.filledTonal(
              icon: glyph,
              tooltip: tooltip,
              onPressed: () => _pick(icon),
            )
          : IconButton(
              icon: glyph,
              tooltip: tooltip,
              onPressed: () => _pick(icon),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          title: Text(
            l10n.methodIconChoose,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.m),
            child: Wrap(
              spacing: Spacing.xs,
              runSpacing: Spacing.xs,
              children: [
                for (final icon in MethodIcon.values) _icon(context, icon),
              ],
            ),
          ),
        ),
        // At the bottom, in the thumb zone, like the sheets' search field.
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Spacing.m,
            Spacing.s,
            Spacing.m,
            Spacing.m,
          ),
          child: TextField(
            controller: _emoji,
            onChanged: _typed,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) {
              if (!_invalid) Navigator.of(context).pop();
            },
            decoration: InputDecoration(
              labelText: l10n.methodIconEmoji,
              hintText: l10n.methodIconEmojiHint,
              errorText: _invalid ? l10n.methodIconEmojiInvalid : null,
            ),
          ),
        ),
      ],
    );
  }
}
