import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import 'section_header.dart';
import 'tokens.dart';

/// Shows a modal radio list; returns `(value: picked)`, or null if dismissed.
///
/// The record wrapper lets callers tell a dismissal from picking a null option.
/// With [searchable] a search field filters the options; with [onCreate] a
/// tile offers to create a value from the typed text and returns it.
/// [groupOf] files options under section headers: a header is inserted whenever
/// the group of consecutive options changes (null = no header), so callers keep
/// the order and headers follow the search filter.
Future<({T value})?> showChoiceSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required T selected,
  required String Function(T) labelOf,
  IconData Function(T)? iconOf,
  bool searchable = false,
  Future<T> Function(String)? onCreate,
  String? Function(T)? groupOf,
}) async {
  final result = await _show<T>(
    context,
    _ChoiceSheet<T>(
      title: title,
      options: options,
      initial: [selected],
      multi: false,
      labelOf: labelOf,
      iconOf: iconOf,
      searchable: searchable,
      onCreate: onCreate,
      groupOf: groupOf,
    ),
  );
  return result is _Single<T> ? (value: result.value) : null;
}

/// Like [showChoiceSheet] but with no current value: plain tiles without radios
/// and nothing is inserted into [options]. Returns `(value: picked)`, or null if
/// dismissed (used to pick a replacement, a recipe or a backup location).
/// [subtitleOf] adds a wrapping second line to a tile (null = none).
Future<({T value})?> showPickSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required String Function(T) labelOf,
  IconData Function(T)? iconOf,
  String? Function(T)? subtitleOf,
  bool searchable = false,
  Future<T> Function(String)? onCreate,
  String? Function(T)? groupOf,
}) async {
  final result = await _show<T>(
    context,
    _ChoiceSheet<T>(
      title: title,
      options: options,
      initial: const [],
      multi: false,
      labelOf: labelOf,
      iconOf: iconOf,
      subtitleOf: subtitleOf,
      searchable: searchable,
      onCreate: onCreate,
      groupOf: groupOf,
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
/// [searchable] and [onCreate] behave as in [showChoiceSheet]; a created value
/// is selected.
Future<List<T>> showMultiChoiceSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required List<T> selected,
  required String Function(T) labelOf,
  IconData Function(T)? iconOf,
  bool searchable = false,
  Future<T> Function(String)? onCreate,
  String? Function(T)? groupOf,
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
      iconOf: iconOf,
      searchable: searchable,
      onCreate: onCreate,
      groupOf: groupOf,
    ),
    dragHandle: true,
  );
  return holder.values;
}

class _Single<T> {
  const _Single(this.value);
  final T value;
}

/// The ticked options of a multi sheet, written by the sheet on every change.
class _Selection<T> {
  _Selection(this.values);
  List<T> values;
}

Future<Object?> _show<T>(
  BuildContext context,
  _ChoiceSheet<T> sheet, {
  bool dragHandle = false,
}) => showModalBottomSheet<Object>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: dragHandle,
  // The multi sheet closes on dismiss: keep a barrier strip to tap (OF7), also
  // on a 640 dp phone where a full-height sheet would leave none.
  constraints: dragHandle
      ? BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85)
      : null,
  builder: (_) => sheet,
);

class _ChoiceSheet<T> extends StatefulWidget {
  const _ChoiceSheet({
    required this.title,
    required this.options,
    required this.initial,
    required this.multi,
    required this.labelOf,
    required this.iconOf,
    required this.searchable,
    required this.onCreate,
    required this.groupOf,
    this.subtitleOf,
    this.holder,
  });

  final String title;
  final List<T> options;
  final List<T> initial;
  final bool multi;
  final String Function(T) labelOf;
  final IconData Function(T)? iconOf;
  final String? Function(T)? subtitleOf;
  final bool searchable;
  final Future<T> Function(String)? onCreate;
  final String? Function(T)? groupOf;

  /// Multi mode only: receives the selection after every change.
  final _Selection<T>? holder;

  @override
  State<_ChoiceSheet<T>> createState() => _ChoiceSheetState<T>();
}

class _ChoiceSheetState<T> extends State<_ChoiceSheet<T>> {
  late final List<T> _items = _withInitial();
  late final Set<T> _chosen = {...widget.initial};
  final _search = TextEditingController();
  String _query = '';
  bool _creating = false;
  bool _createFailed = false;

  /// Options plus any off-list selection, kept in order when comparable.
  List<T> _withInitial() {
    final items = [...widget.options];
    for (final selected in widget.initial) {
      if (items.contains(selected)) continue;
      var at = items.length;
      if (selected is Comparable) {
        for (var i = 0; i < items.length; i++) {
          final o = items[i];
          if (o is Comparable && o.compareTo(selected) > 0) {
            at = i;
            break;
          }
        }
      }
      items.insert(at, selected);
    }
    return items;
  }

  /// Writes the ticked options, in list order, to the holder (multi mode).
  void _publish() {
    widget.holder?.values = [
      for (final o in _items)
        if (_chosen.contains(o)) o,
    ];
  }

  @override
  void initState() {
    super.initState();
    _publish();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _trimmed => _query.trim();

  bool get _canCreate =>
      widget.onCreate != null &&
      _trimmed.isNotEmpty &&
      !_items.any(
        (o) => widget.labelOf(o).toLowerCase() == _trimmed.toLowerCase(),
      );

  Future<void> _create() async {
    if (_creating) return;
    setState(() => _creating = true);
    final T created;
    try {
      created = await widget.onCreate!(_trimmed);
    } on Exception {
      if (!mounted) return;
      setState(() {
        _creating = false;
        _createFailed = true;
      });
      return;
    }
    if (!mounted) return;
    setState(() => _creating = false);
    if (!widget.multi) {
      Navigator.of(context).pop(_Single<T>(created));
      return;
    }
    setState(() {
      if (!_items.contains(created)) _items.add(created);
      _chosen.add(created);
      _query = '';
      _search.clear();
      _publish();
    });
  }

  /// [shown] as tiles, with a header whenever the group changes (null = none).
  List<Widget> _withHeaders(List<T> shown, Widget Function(T) tile) {
    final groupOf = widget.groupOf;
    final children = <Widget>[];
    String? current;
    for (final o in shown) {
      final group = groupOf?.call(o);
      if (group != null && group != current) children.add(SectionHeader(group));
      current = group;
      children.add(tile(o));
    }
    return children;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final needle = _trimmed.toLowerCase();
    final shown = [
      for (final o in _items)
        if (needle.isEmpty || widget.labelOf(o).toLowerCase().contains(needle))
          o,
    ];
    // With icons the icon leads and the control moves to the trailing side.
    final iconOf = widget.iconOf;
    final affinity = iconOf == null
        ? ListTileControlAffinity.platform
        : ListTileControlAffinity.trailing;
    Widget? leading(T o) => iconOf == null ? null : Icon(iconOf(o));
    final subtitleOf = widget.subtitleOf;
    Widget? subtitle(T o) {
      final text = subtitleOf?.call(o);
      return text == null ? null : Text(text);
    }

    final Widget Function(T) tile = widget.multi
        ? (o) => CheckboxListTile(
            value: _chosen.contains(o),
            title: Text(widget.labelOf(o)),
            subtitle: subtitle(o),
            secondary: leading(o),
            controlAffinity: affinity,
            onChanged: (on) => setState(() {
              on == true ? _chosen.add(o) : _chosen.remove(o);
              _publish();
            }),
          )
        : widget.initial.isEmpty
        // Pick mode: nothing is current, so no radios (a null option would
        // otherwise look checked next to a null group value).
        ? (o) => ListTile(
            leading: leading(o),
            title: Text(widget.labelOf(o)),
            subtitle: subtitle(o),
            onTap: () => Navigator.of(context).pop(_Single<T>(o)),
          )
        : (o) => RadioListTile<T>(
            value: o,
            title: Text(widget.labelOf(o)),
            subtitle: subtitle(o),
            secondary: leading(o),
            controlAffinity: affinity,
          );
    final rows = Column(children: _withHeaders(shown, tile));
    final Widget list = widget.multi || widget.initial.isEmpty
        ? rows
        : RadioGroup<T>(
            groupValue: widget.initial.first,
            onChanged: (v) => Navigator.of(context).pop(_Single<T>(v as T)),
            child: rows,
          );

    // The multi sheet has no Done bar: its last row clears the home indicator
    // (the modal's SafeArea only covers the top).
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final safeBottom = widget.multi && inset == 0
        ? MediaQuery.viewPaddingOf(context).bottom
        : 0.0;
    return Padding(
      padding: EdgeInsets.only(bottom: inset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            title: Text(
              widget.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.only(
                bottom: widget.searchable ? 0 : safeBottom,
              ),
              child: list,
            ),
          ),
          if (widget.searchable) ...[
            if (_canCreate)
              ListTile(
                leading: const Icon(Icons.add),
                title: Text(l10n.catalogAddCustom(_trimmed)),
                enabled: !_creating,
                onTap: _create,
              ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                Spacing.m,
                Spacing.s,
                Spacing.m,
                Spacing.m + safeBottom,
              ),
              child: TextField(
                controller: _search,
                onChanged: (v) => setState(() {
                  _query = v;
                  _createFailed = false;
                }),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  errorText: _createFailed ? l10n.commonSaveError : null,
                  hintText: l10n.catalogSearchHint,
                  prefixIcon: const Icon(Icons.search),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
