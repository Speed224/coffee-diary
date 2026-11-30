/// Why an import was refused (ADR-0020).
enum ImportProblem {
  /// Not a ZIP or JSON file, or damaged.
  unreadable,

  /// A file, but not a Coffee Diary backup.
  notBackup,

  /// Made by a newer app version.
  newerVersion,

  /// A size or entry limit was exceeded.
  tooLarge,

  /// Values the app can't accept.
  invalidData,

  /// A row points at data that is not in the file.
  brokenReference,

  /// Writing to the database failed (nothing was changed).
  failed,
}

/// Thrown when a file can't be imported; the data is untouched.
class ImportException implements Exception {
  /// Creates the exception; [table] and [row] locate the problem, [version]
  /// is the file's data version for [ImportProblem.newerVersion].
  const ImportException(this.problem, {this.table, this.row, this.version});

  /// What went wrong.
  final ImportProblem problem;

  /// The table key (JSON array name), when known.
  final String? table;

  /// The row's primary key, or `#<index>` when it has none, when known.
  final String? row;

  /// The file's schema version, for [ImportProblem.newerVersion].
  final int? version;

  @override
  String toString() =>
      'ImportException(${problem.name}'
      '${table == null ? '' : ', $table'}${row == null ? '' : ', $row'}'
      '${version == null ? '' : ', v$version'})';
}
