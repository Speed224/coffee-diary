import 'package:drift/drift.dart';

/// The one serializer for every exported row (ADR-0010): ISO-8601 UTC dates.
const exportSerializer = ValueSerializer.defaults(
  serializeDateTimeValuesAsString: true,
);
