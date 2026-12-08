import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/stock/coffee_origins.dart';
import '../data/coffees_repository.dart';
import 'widgets/coffee_origin_fields.dart';

/// The origin blocks of the coffee form (R20, RB7-RB8): at least one block,
/// at most [maxCoffeeOrigins]. Notifies on add, remove and every change of a
/// block (typing included).
class CoffeeOriginsController extends ChangeNotifier {
  /// Starts from the stored [origins]; none gives one empty block.
  ///
  /// [onChoice] runs when a catalog choice of a block changes (the form
  /// marks itself dirty); typing is the form's own business.
  CoffeeOriginsController(List<CoffeeOriginView> origins, {this.onChoice}) {
    for (final o in origins) {
      _add(
        CoffeeOriginController(
          region: o.origin.region,
          altitude: o.altitude,
          percent: o.origin.percent,
          itemIds: {
            for (final e in o.items.entries)
              e.key: [for (final i in e.value) i.id],
          },
        ),
      );
    }
    if (_blocks.isEmpty) _add(CoffeeOriginController());
  }

  /// Called when a block's catalog choice changes.
  final VoidCallback? onChoice;

  final List<CoffeeOriginController> _blocks = [];

  void _choiceChanged() {
    onChoice?.call();
    notifyListeners();
  }

  /// The blocks in order.
  List<CoffeeOriginController> get blocks => List.unmodifiable(_blocks);

  /// Whether the coffee has two or more blocks (percentages show).
  bool get isBlend => _blocks.length > 1;

  /// Whether another block can be added.
  bool get canAdd => _blocks.length < maxCoffeeOrigins;

  void _add(CoffeeOriginController c) {
    c.addListener(_choiceChanged);
    c.percent.addListener(notifyListeners);
    _blocks.add(c);
  }

  /// Adds an empty block.
  void add() {
    if (!canAdd) return;
    _add(CoffeeOriginController());
    notifyListeners();
  }

  /// Removes block [i]; back to one block, its percentage is cleared (RB8).
  void remove(int i) {
    final gone = _blocks.removeAt(i);
    gone.removeListener(_choiceChanged);
    gone.percent.removeListener(notifyListeners);
    if (_blocks.length == 1) _blocks.first.percent.clear();
    notifyListeners();
    WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose());
  }

  CoffeeOriginDraft _draftOf(CoffeeOriginController b, {int? percent}) =>
      CoffeeOriginDraft(
        percent: percent,
        region: b.region.text,
        altitude: b.altitude.value,
        itemIds: {
          for (final kind in originKinds)
            if (b.idsOf(kind).isNotEmpty) kind: b.idsOf(kind),
        },
      );

  /// The drafts to save: the filled blocks only. A lone filled block has no
  /// percentage (RB5), whatever the other, blank blocks hold.
  List<CoffeeOriginDraft> get drafts {
    final filled = [
      for (final b in _blocks)
        if (!_draftOf(b).isEmpty) b,
    ];
    return [
      for (final b in filled)
        _draftOf(b, percent: filled.length > 1 ? b.percentValue : null),
    ];
  }

  /// The percentages of the saved origins (null = not set).
  List<int?> get percents => [for (final d in drafts) d.percent];

  /// The effective shares of the saved origins (equal when the percentages
  /// are invalid, so a bar can still draw).
  List<double> get shares {
    final p = percents;
    try {
      checkOriginPercents(p);
      return originShares(p);
    } on ArgumentError {
      return originShares([for (final _ in p) null]);
    }
  }

  /// The percentage problem (RB5): `over` (a sum above 100, or exactly 100
  /// with some origin unset), `not100` (all set, below 100), or null.
  OriginPercentProblem? get problem {
    final p = percents;
    if (p.length < 2) return null;
    final set = p.nonNulls.toList();
    if (set.isEmpty) return null;
    final sum = set.fold<int>(0, (a, b) => a + b);
    if (sum > 100) return OriginPercentProblem.over;
    if (set.length == p.length) {
      return sum == 100 ? null : OriginPercentProblem.not100;
    }
    return sum == 100 ? OriginPercentProblem.over : null;
  }

  /// Fills block 1 from a label scan: [ids] per kind, [region], [altitude].
  void fillFirst({
    Map<CatalogKind, List<String>> ids = const {},
    String? region,
  }) {
    final first = _blocks.first;
    for (final e in ids.entries) {
      if (e.key.perOrigin) first.setIds(e.key, e.value);
    }
    if (region != null) first.region.text = region;
  }

  @override
  void dispose() {
    for (final b in _blocks) {
      b.dispose();
    }
    super.dispose();
  }
}

/// What is wrong with the percentages of a coffee's origins.
enum OriginPercentProblem {
  /// They leave no share to the origins without one, or exceed 100 %.
  over,

  /// Every origin has one and they do not add up to 100 %.
  not100,
}
