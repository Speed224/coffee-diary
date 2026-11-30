/// The mechanics shared by the comma-list converters (ADR-0013).
///
/// SQL form: items joined by `,` (`''` = none). JSON form: a `List<Object?>`
/// because `jsonDecode` yields `List<dynamic>`. Items [parse] rejects (returns
/// null) are dropped when reading.
class CsvListCodec<T extends Object> {
  /// Creates a codec.
  ///
  /// [parse] reads one item from its SQL text or JSON value; [format] writes
  /// the SQL text and [toJsonItem] the JSON value of an item.
  const CsvListCodec({
    required this.parse,
    required this.format,
    required this.toJsonItem,
  });

  /// Reads one item (a SQL string or a JSON value); null drops it.
  final T? Function(Object? item) parse;

  /// The SQL text of an item.
  final String Function(T item) format;

  /// The JSON value of an item.
  final Object? Function(T item) toJsonItem;

  /// Reads the items of a SQL string, dropping unknown ones.
  List<T> fromSql(String sql) => sql.isEmpty ? [] : fromJson(sql.split(','));

  /// Reads the items of a JSON list, dropping unknown ones.
  List<T> fromJson(Iterable<Object?> json) => [
    for (final item in json)
      if (parse(item) case final T value) value,
  ];

  /// The SQL string of [items].
  String toSql(Iterable<T> items) => items.map(format).join(',');

  /// The JSON list of [items].
  List<Object?> toJson(Iterable<T> items) => [
    for (final item in items) toJsonItem(item),
  ];
}
