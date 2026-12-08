import 'package:material_ui/material_ui.dart';

import '../../../core/brew/blend.dart';
import '../../../core/stock/stock_math.dart';
import '../../../core/utils/numbers.dart';

/// One bag row of the brew form: the bag and its grams field (used from two
/// bags on). [autofocus] is set on a row added by the user (BL9).
class BlendRow {
  /// Creates a row.
  BlendRow(this.lotId, String grams, {this.autofocus = false})
    : grams = TextEditingController(text: grams);

  /// The bag.
  String lotId;

  /// The typed grams of this part.
  final TextEditingController grams;

  /// Whether the grams field takes focus when first shown.
  final bool autofocus;
}

/// The bags of the brew being edited (R20, BL7-BL11): one row = a single
/// coffee whose grams are the Dose; two or more = a blend whose Dose is the
/// read-only sum of the rows' grams. Notifies on every change, grams typing
/// included.
class BrewBlendController extends ChangeNotifier {
  /// Starts with [initial] (none, one or a blend); [dose] is the form's Dose
  /// text controller, which this writes in blend mode.
  BrewBlendController({
    required this.locale,
    required this.dose,
    List<({String lotId, double grams})> initial = const [],
  }) {
    for (final p in initial) {
      _add(BlendRow(p.lotId, initial.length > 1 ? _format(p.grams) : ''));
    }
  }

  /// Locale for number text.
  final String locale;

  /// The Dose field's text.
  final TextEditingController dose;

  final List<BlendRow> _rows = [];

  /// The rows in order.
  List<BlendRow> get rows => List.unmodifiable(_rows);

  /// Whether the brew is a blend (two or more rows).
  bool get isBlend => _rows.length > 1;

  String _format(double grams) => formatFieldDecimal(locale, grams);

  void _add(BlendRow row) {
    row.grams.addListener(_onGrams);
    _rows.add(row);
  }

  void _onGrams() {
    if (isBlend) _writeSum();
    notifyListeners();
  }

  void _writeSum() {
    final typed = [for (final r in _rows) parseDecimal(r.grams.text)];
    final sum = typed.fold<double>(0, (a, g) => a + (g ?? 0));
    final text = typed.every((g) => g == null) ? '' : _format(roundGrams(sum));
    if (dose.text != text) dose.text = text;
  }

  /// Makes Dose the sum again (after a recipe loaded its own dose).
  void resync() {
    if (isBlend) _writeSum();
  }

  /// One bag, or none with a null [lotId] (the "No bag" choice).
  void setSingle(String? lotId) {
    final gone = [..._rows];
    for (final r in gone) {
      r.grams.removeListener(_onGrams);
    }
    _rows.clear();
    // Disposed after the rebuild that stops using them.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final r in gone) {
        r.grams.dispose();
      }
    });
    if (lotId != null) _add(BlendRow(lotId, ''));
    notifyListeners();
  }

  /// Adds a coffee to the blend. Going from one row to two, the first row
  /// takes the typed Dose as its grams (BL9).
  void add(String lotId) {
    if (_rows.isEmpty) return setSingle(lotId);
    if (_rows.length >= maxBlendParts) return;
    if (_rows.length == 1) _rows.first.grams.text = dose.text;
    _add(BlendRow(lotId, '', autofocus: true));
    _writeSum();
    notifyListeners();
  }

  /// Another bag in row [i].
  void replace(int i, String lotId) {
    _rows[i].lotId = lotId;
    notifyListeners();
  }

  /// Takes row [i] out of the blend; back to one row, Dose is editable again
  /// and holds that row's grams (BL10-BL11).
  void remove(int i) {
    final gone = _rows.removeAt(i);
    gone.grams.removeListener(_onGrams);
    if (_rows.length == 1) dose.text = _rows.first.grams.text;
    if (isBlend) _writeSum();
    notifyListeners();
    // Disposed after the rebuild that stops using it.
    WidgetsBinding.instance.addPostFrameCallback((_) => gone.grams.dispose());
  }

  /// The parts to save; a single bag takes the Dose as its grams.
  List<BlendPartDraft> get drafts => [
    for (final r in _rows)
      (
        lotId: r.lotId,
        grams: isBlend ? parseDecimal(r.grams.text) : parseDecimal(dose.text),
      ),
  ];

  @override
  void dispose() {
    for (final r in _rows) {
      r.grams.dispose();
    }
    super.dispose();
  }
}
