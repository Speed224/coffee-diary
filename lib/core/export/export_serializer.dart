import 'package:drift/drift.dart';

/// The one serializer for every exported row (ADR-0010): dates are ISO-8601
/// text in UTC (whatever zone the value was read in), the rest is drift's
/// default.
const ValueSerializer exportSerializer = _ExportSerializer();

class _ExportSerializer extends ValueSerializer {
  const _ExportSerializer();

  static const ValueSerializer _defaults = ValueSerializer.defaults(
    serializeDateTimeValuesAsString: true,
  );

  @override
  T fromJson<T>(dynamic json) => _defaults.fromJson<T>(json);

  @override
  dynamic toJson<T>(T value) => value is DateTime
      ? value.toUtc().toIso8601String()
      : _defaults.toJson<T>(value);
}
