import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../utils/text.dart';
import 'form_page.dart';

/// A [FormPage] with a required name and optional notes (grinders, catalog values).
///
/// [nameError] runs after the required check on the trimmed name and returns an
/// error text or null. [onSave] receives the trimmed name and the notes, or
/// null when blank; it navigates itself on success.
class NameFormPage extends StatefulWidget {
  /// Creates the form; notes are shown only when [withNotes] is true.
  const NameFormPage({
    required this.title,
    required this.nameLabel,
    required this.onSave,
    this.initialName,
    this.initialNotes,
    this.withNotes = false,
    this.nameError,
    this.children = const [],
    this.controller,
    super.key,
  });

  /// App bar title.
  final String title;

  /// Label of the name field.
  final String nameLabel;

  /// Starting name (edit).
  final String? initialName;

  /// Starting notes (edit).
  final String? initialNotes;

  /// Whether to show the notes field.
  final bool withNotes;

  /// Extra name validation, e.g. duplicates; null means valid.
  final String? Function(String trimmed)? nameError;

  /// Extra fields shown between the name and the notes.
  final List<Widget> children;

  /// Lets [children] (chip fields, pickers) mark the form dirty.
  final FormPageController? controller;

  /// Persists the values.
  final Future<void> Function(String name, String? notes) onSave;

  @override
  State<NameFormPage> createState() => _NameFormPageState();
}

class _NameFormPageState extends State<NameFormPage> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _notes = TextEditingController(text: widget.initialNotes);

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  String? _validateName(String? text, AppLocalizations l10n) {
    final name = (text ?? '').trim();
    if (name.isEmpty) return l10n.validationRequired;
    return widget.nameError?.call(name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return FormPage(
      title: widget.title,
      guardDiscard: true,
      controller: widget.controller,
      onSave: () => widget.onSave(_name.text.trim(), blankToNull(_notes.text)),
      children: [
        TextFormField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) => _validateName(v, l10n),
          decoration: InputDecoration(labelText: widget.nameLabel),
        ),
        ...widget.children,
        if (widget.withNotes)
          TextFormField(
            controller: _notes,
            textCapitalization: TextCapitalization.sentences,
            minLines: 1,
            maxLines: 4,
            decoration: InputDecoration(labelText: l10n.fieldNotes),
          ),
      ],
    );
  }
}
