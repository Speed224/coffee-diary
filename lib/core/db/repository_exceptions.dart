/// Thrown when deleting a row that other rows still reference (ADR-0012).
class InUseException implements Exception {
  /// Creates the exception.
  const InUseException();

  @override
  String toString() => '$runtimeType: referenced by other rows';
}

/// Thrown when updating or reading a row that no longer exists, for example
/// after a double tap on a just-deleted list row.
class NotFoundException implements Exception {
  /// Creates the exception.
  const NotFoundException();

  @override
  String toString() => 'NotFoundException: row does not exist';
}

/// Thrown when a custom label already exists in its kind (ADR-0012).
class DuplicateNameException implements Exception {
  /// Creates the exception.
  const DuplicateNameException();

  @override
  String toString() => 'DuplicateNameException: name already exists';
}
