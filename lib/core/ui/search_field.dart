import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../settings/settings_providers.dart';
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
///
/// One row: the field, then the [actions] (the page's buttons, e.g. Stock's
/// camera and +) toward the hand's side: the row runs left to right for a
/// right-hand layout and mirrored for a left-hand one, so the last action
/// sits at the side's edge (`Spacing.edgeSafe`). With `search: false` there
/// is no frame and no field, and the actions keep their place.
class BottomSearchBar extends ConsumerWidget {
  /// Wraps a [SearchField] with these arguments.
  const BottomSearchBar({
    required this.hint,
    required this.onChanged,
    this.controller,
    this.actions = const [],
    this.search = true,
    super.key,
  });

  /// See [SearchField.hint].
  final String hint;

  /// See [SearchField.onChanged].
  final ValueChanged<String> onChanged;

  /// See [SearchField.controller].
  final TextEditingController? controller;

  /// Buttons beside the field, listed inner to outer ([camera, +]).
  final List<Widget> actions;

  /// Whether the field (and the frame) shows.
  final bool search;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Directionality.of(context);
    Widget cell(Widget w) => Directionality(textDirection: text, child: w);
    // Physical order, like HandedActionPair; the field's key keeps its focus
    // when the actions come and go.
    final children = [
      Expanded(
        key: const ValueKey(#search),
        child: search
            ? cell(
                SearchField(
                  hint: hint,
                  onChanged: onChanged,
                  controller: controller,
                ),
              )
            : const SizedBox.shrink(),
      ),
      for (final a in actions) cell(a),
    ];
    final row = SafeArea(
      top: false,
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Spacing.edgeSafe,
          vertical: Spacing.m,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            spacing: Spacing.s,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: ref.watch(handednessProvider).leftSide
                ? children.reversed.toList()
                : children,
          ),
        ),
      ),
    );
    return search ? ActionBarFrame(child: row) : row;
  }
}
