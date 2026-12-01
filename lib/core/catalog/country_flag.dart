/// The emoji flag of the ISO 3166-1 alpha-2 code [iso2] (two ASCII letters,
/// any case), or null for anything else.
String? countryFlag(String? iso2) {
  if (iso2 == null || iso2.length != 2) return null;
  final codes = <int>[];
  for (final unit in iso2.toUpperCase().codeUnits) {
    if (unit < 0x41 || unit > 0x5A) return null;
    codes.add(0x1F1E6 + (unit - 0x41));
  }
  return String.fromCharCodes(codes);
}
