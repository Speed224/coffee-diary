part of 'choice_sheet.dart';

class _Single<T> {
  const _Single(this.value);
  final T value;
}

/// The ticked options of a multi sheet, written by the sheet on every change.
class _Selection<T> {
  _Selection(this.values);
  List<T> values;
}

class _ChoiceSheet<T> extends StatefulWidget {
  const _ChoiceSheet({
    required this.title,
    required this.options,
    required this.initial,
    required this.multi,
    required this.labelOf,
    required this.leadingOf,
    required this.searchable,
    required this.onCreate,
    required this.groupOf,
    this.tagOf,
    this.titleOf,
    this.subtitleOf,
    this.createErrorText,
    this.holder,
  });

  final String title;
  final List<T> options;
  final List<T> initial;
  final bool multi;
  final String Function(T) labelOf;
  final Widget Function(T)? leadingOf;
  final String? Function(T)? subtitleOf;
  final bool searchable;
  final Future<T> Function(String)? onCreate;
  final String? Function(T)? groupOf;
  final Widget? Function(T)? tagOf;
  final Widget Function(T option, bool selected)? titleOf;

  /// Inline error after a failed [onCreate]; null = the generic save error.
  final String? createErrorText;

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

  /// Offers to create the typed text unless an option already folds to it
  /// ("caffe" when "Caffè" exists).
  bool get _canCreate {
    if (widget.onCreate == null || _trimmed.isEmpty) return false;
    final typed = foldForSearch(_trimmed);
    return !_items.any((o) => foldForSearch(widget.labelOf(o)) == typed);
  }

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
    final needle = foldForSearch(_trimmed);
    final shown = [
      for (final o in _items)
        if (needle.isEmpty || foldedContains(widget.labelOf(o), needle)) o,
    ];
    // With icons the icon leads and the control moves to the trailing side.
    final leadingOf = widget.leadingOf;
    final affinity = leadingOf == null
        ? ListTileControlAffinity.platform
        : ListTileControlAffinity.trailing;
    Widget? leading(T o) => leadingOf?.call(o);
    final subtitleOf = widget.subtitleOf;
    final titleOf = widget.titleOf;
    Widget title(T o) => titleOf != null
        ? titleOf(o, widget.initial.contains(o))
        : TaggedLabel(label: widget.labelOf(o), tag: widget.tagOf?.call(o));
    Widget? subtitle(T o) {
      final text = subtitleOf?.call(o);
      return text == null ? null : Text(text);
    }

    final Widget Function(T) tile = widget.multi
        ? (o) => CheckboxListTile(
            value: _chosen.contains(o),
            title: title(o),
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
            title: title(o),
            subtitle: subtitle(o),
            onTap: () => Navigator.of(context).pop(_Single<T>(o)),
          )
        // One group per tile, so the callback knows its option: a radio
        // never reports the current value again, and `toggleable` makes a
        // tap on the current choice report (null) too, so it closes the
        // sheet with that choice instead of doing nothing.
        : (o) => RadioGroup<T>(
            groupValue: widget.initial.first,
            onChanged: (_) => Navigator.of(context).pop(_Single<T>(o)),
            child: RadioListTile<T>(
              value: o,
              toggleable: true,
              title: title(o),
              subtitle: subtitle(o),
              secondary: leading(o),
              controlAffinity: affinity,
            ),
          );
    final list = Column(children: _withHeaders(shown, tile));

    // showSafeSheet keeps the sheet clear of the keyboard, the system inset
    // and rounded screen corners.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          title: Text(
            widget.title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        Flexible(child: SingleChildScrollView(child: list)),
        if (widget.searchable) ...[
          if (_canCreate)
            ListTile(
              leading: const Icon(addIcon),
              title: Text(l10n.catalogAddCustom(_trimmed)),
              enabled: !_creating,
              onTap: _create,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Spacing.m,
              Spacing.s,
              Spacing.m,
              Spacing.m,
            ),
            child: SearchField(
              controller: _search,
              onChanged: (v) => setState(() {
                _query = v;
                _createFailed = false;
              }),
              errorText: _createFailed
                  ? (widget.createErrorText ?? l10n.commonSaveError)
                  : null,
              hint: widget.onCreate == null
                  ? l10n.catalogSearchHint
                  : l10n.catalogSearchOrAddHint,
            ),
          ),
        ],
      ],
    );
  }
}
