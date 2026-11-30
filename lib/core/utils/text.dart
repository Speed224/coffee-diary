/// Trims [text]; blank becomes `null` (the optional-text storage rule).
String? blankToNull(String? text) {
  final t = text?.trim();
  return t == null || t.isEmpty ? null : t;
}

/// The required-name rule: [text] trimmed, or an [ArgumentError] when it is
/// null or blank. [name] is the argument name in the error.
String requireName(String? text, [String name = 'name']) =>
    blankToNull(text) ?? (throw ArgumentError.value(text, name, 'is blank'));
