/// Trims [text]; blank becomes `null` (the optional-text storage rule).
String? blankToNull(String? text) {
  final t = text?.trim();
  return t == null || t.isEmpty ? null : t;
}
