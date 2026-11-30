/// Fixed timestamp of seeded rows, so every device agrees (ADR-0008, ADR-0011).
final DateTime builtInTimestamp = DateTime.utc(2026);

/// Deterministic id of a built-in row: `<namespace>:<key>`.
String builtInId(String namespace, String key) => '$namespace:$key';
