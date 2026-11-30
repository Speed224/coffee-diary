import 'package:drift/drift.dart';

import 'csv_list_converter.dart';

/// Stores the pour marks of a brew as ascending milliseconds (ADR-0013).
///
/// SQL: ints joined by `,` (`''` = none). JSON: a list of ints. Reading drops
/// non-int items and sorts.
class PourMarksConverter extends TypeConverter<List<int>, String>
    with JsonTypeConverter2<List<int>, String, List<Object?>> {
  /// Creates the converter.
  const PourMarksConverter();

  static const CsvListCodec<int> _codec = CsvListCodec<int>(
    parse: _parse,
    format: _format,
    toJsonItem: _json,
  );

  static int? _parse(Object? item) =>
      item is int ? item : (item is String ? int.tryParse(item) : null);

  static String _format(int ms) => '$ms';

  static Object? _json(int ms) => ms;

  static List<int> _sorted(List<int> ms) => [...ms]..sort();

  @override
  List<int> fromSql(String fromDb) => _sorted(_codec.fromSql(fromDb));

  @override
  String toSql(List<int> value) => _codec.toSql(_sorted(value));

  @override
  List<int> fromJson(List<Object?> json) => _sorted(_codec.fromJson(json));

  @override
  List<Object?> toJson(List<int> value) => _codec.toJson(_sorted(value));
}
