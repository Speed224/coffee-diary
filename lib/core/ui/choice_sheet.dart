import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../utils/fold.dart';
import 'icon_action_button.dart';
import 'safe_bottom.dart';
import 'search_field.dart';
import 'section_header.dart';
import 'status_chip.dart';
import 'tokens.dart';

part 'choice_sheet_view.dart';

/// Shows a modal radio list; returns `(value: picked)`, or null if dismissed.
///
/// The record wrapper lets callers tell a dismissal from picking a null option.
/// With [searchable] a search field filters the options (case and accents
/// ignored, see [foldForSearch]); with [onCreate] a tile offers to create a
/// value from the typed text and returns it, and the hint says so.
/// [groupOf] files options under section headers: a header is inserted whenever
/// the group of consecutive options changes (null = no header), so callers keep
/// the order and headers follow the search filter. [subtitleOf] adds a
/// wrapping second line to a tile (null = none). [tagOf] adds a small tag
/// after the label (the source tag, ADR-0043; the label ellipsizes first).
/// [titleOf] replaces the title widget of a tile (e.g. a rich row; its
/// `selected` says whether the option is the current value); [labelOf] still
/// feeds the search and the create check. When [onCreate] throws, the search
/// field shows [createErrorText] (default: the generic save error).
Future<({T value})?> showChoiceSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required T selected,
  required String Function(T) labelOf,
  Widget Function(T)? leadingOf,
  String? Function(T)? subtitleOf,
  bool searchable = false,
  Future<T> Function(String)? onCreate,
  String? Function(T)? groupOf,
  Widget? Function(T)? tagOf,
  Widget Function(T option, bool selected)? titleOf,
  String? createErrorText,
}) async {
  final result = await _show<T>(
    context,
    _ChoiceSheet<T>(
      title: title,
      options: options,
      initial: [selected],
      createErrorText: createErrorText,
      titleOf: titleOf,
      multi: false,
      labelOf: labelOf,
      leadingOf: leadingOf,
      subtitleOf: subtitleOf,
      searchable: searchable,
      onCreate: onCreate,
      groupOf: groupOf,
      tagOf: tagOf,
    ),
  );
  return result is _Single<T> ? (value: result.value) : null;
}

/// Like [showChoiceSheet] but with no current value: plain tiles without radios
/// and nothing is inserted into [options]. Returns `(value: picked)`, or null if
/// dismissed (used to pick a replacement, a recipe or a backup location).
/// [subtitleOf] adds a wrapping second line to a tile (null = none), [tagOf]
/// a tag after the label.
Future<({T value})?> showPickSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required String Function(T) labelOf,
  Widget Function(T)? leadingOf,
  String? Function(T)? subtitleOf,
  bool searchable = false,
  Future<T> Function(String)? onCreate,
  String? Function(T)? groupOf,
  Widget? Function(T)? tagOf,
}) async {
  final result = await _show<T>(
    context,
    _ChoiceSheet<T>(
      title: title,
      options: options,
      initial: const [],
      multi: false,
      labelOf: labelOf,
      leadingOf: leadingOf,
      subtitleOf: subtitleOf,
      searchable: searchable,
      onCreate: onCreate,
      groupOf: groupOf,
      tagOf: tagOf,
    ),
  );
  return result is _Single<T> ? (value: result.value) : null;
}

/// Shows a modal checkbox list and returns the chosen values (in [options]
/// order, off-list [selected] values in place) when the sheet closes in any way:
/// barrier tap, swipe down or Back. There is no Done button; the sheet shows a
/// drag handle and keeps the selection in a holder, so a dismissal is never a
/// cancel.
///
/// [searchable], [onCreate] and [tagOf] behave as in [showChoiceSheet]; a
/// created value is selected.
Future<List<T>> showMultiChoiceSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required List<T> selected,
  required String Function(T) labelOf,
  Widget Function(T)? leadingOf,
  bool searchable = false,
  Future<T> Function(String)? onCreate,
  String? Function(T)? groupOf,
  Widget? Function(T)? tagOf,
}) async {
  final holder = _Selection<T>([...selected]);
  await _show<T>(
    context,
    _ChoiceSheet<T>(
      title: title,
      options: options,
      initial: selected,
      multi: true,
      holder: holder,
      labelOf: labelOf,
      leadingOf: leadingOf,
      searchable: searchable,
      onCreate: onCreate,
      groupOf: groupOf,
      tagOf: tagOf,
    ),
    dragHandle: true,
  );
  return holder.values;
}

Future<Object?> _show<T>(
  BuildContext context,
  _ChoiceSheet<T> sheet, {
  bool dragHandle = false,
}) => showSafeSheet<Object>(
  context: context,
  showDragHandle: dragHandle,
  // The multi sheet closes on dismiss: keep a barrier strip to tap (OF7), also
  // on a 640 dp phone where a full-height sheet would leave none.
  constraints: dragHandle
      ? BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85)
      : null,
  builder: (_) => sheet,
);
