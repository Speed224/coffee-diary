import 'package:material_ui/material_ui.dart';

import 'handed.dart';
import 'tokens.dart';

/// The one search field of the app: a text field with the search glyph and
/// the keyboard's search action, always in the thumb zone at the bottom (a
/// choice sheet's last row, [BottomSearchBar] on a page). It only reports
/// the text; matching stays with the caller.
class SearchField extends StatelessWidget {
  /// Shows [hint] while empty and reports every change to [onChanged].
  const SearchField({
    required this.hint,
    required this.onChanged,
    this.controller,
    this.errorText,
    super.key,
  });

  /// The placeholder ("Search coffees", "Search or add").
  final String hint;

  /// Called with the text after every change.
  final ValueChanged<String> onChanged;

  /// Optional controller (to clear or restore the text).
  final TextEditingController? controller;

  /// A message under the field (e.g. a failed "Add"); null for none.
  final String? errorText;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    textInputAction: TextInputAction.search,
    decoration: InputDecoration(
      errorText: errorText,
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
    ),
  );
}

/// A page's [SearchField] as a bar at the bottom, in the look of a bottom
/// action bar ([ActionBarFrame]), above the navigation and, while typing,
/// above the keyboard (the page lifts it, e.g. the shell for Stock).
class BottomSearchBar extends StatelessWidget {
  /// Wraps a [SearchField] with these arguments.
  const BottomSearchBar({
    required this.hint,
    required this.onChanged,
    this.controller,
    super.key,
  });

  /// See [SearchField.hint].
  final String hint;

  /// See [SearchField.onChanged].
  final ValueChanged<String> onChanged;

  /// See [SearchField.controller].
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) => ActionBarFrame(
    child: SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.m,
          vertical: Spacing.s,
        ),
        child: SearchField(
          hint: hint,
          onChanged: onChanged,
          controller: controller,
        ),
      ),
    ),
  );
}
