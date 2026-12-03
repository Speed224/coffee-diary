import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/platform/ocr_page.dart';
import 'package:coffee_diary/features/scan/data/label_lexicon.dart';
import 'package:coffee_diary/features/scan/data/label_lexicon_builder.dart';
import 'package:coffee_diary/features/scan/data/label_parser.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter/widgets.dart';

final _epoch = DateTime.utc(2026);

/// Every built-in catalog item, with the ids the app seeds (`<kind>:<key>`).
List<CatalogItem> builtInItems() => [
  for (final kind in CatalogKind.values)
    for (final key in kind.builtInKeys)
      CatalogItem(
        id: '${kind.name}:$key',
        createdAt: _epoch,
        updatedAt: _epoch,
        kind: kind,
        builtInKey: key,
      ),
];

/// A custom catalog item.
CatalogItem customItem(CatalogKind kind, String id, String label) =>
    CatalogItem(
      id: id,
      createdAt: _epoch,
      updatedAt: _epoch,
      kind: kind,
      label: label,
    );

/// The localizations of every shipped locale.
List<AppLocalizations> allL10ns() => [
  for (final locale in AppLocalizations.supportedLocales)
    lookupAppLocalizations(Locale(locale.languageCode)),
];

/// A lexicon over the built-ins (plus [custom] items, [roasters] and coffee
/// [names]).
LabelLexicon testLexicon({
  List<CatalogItem> custom = const [],
  List<String> roasters = const [],
  List<String> names = const [],
}) => buildLabelLexicon(
  items: [...builtInItems(), ...custom],
  l10ns: allL10ns(),
  roasters: roasters,
  names: names,
);

/// Reads `test/fixtures/ocr/<name>.json` (a list of pages).
List<OcrPage> loadOcr(String name) {
  final json = jsonDecode(
    File('test/fixtures/ocr/$name.json').readAsStringSync(),
  ) as List<Object?>;
  return [for (final p in json) OcrPage.fromJson(p! as List<Object?>)];
}

/// One page from plain texts: 0.03 high, top to bottom (`height` per line).
OcrPage pageOf(List<String> texts, {double height = 0.03}) => OcrPage([
  for (var i = 0; i < texts.length; i++)
    OcrLine(
      text: texts[i],
      left: 0.1,
      top: 0.05 + i * (height + 0.02),
      width: 0.6,
      height: height,
    ),
]);

/// The fixed "today" of label tests (roast dates are never after it).
final scanToday = DateTime(2026, 12, 1);

/// Parses [pages] with [lexicon] on [scanToday].
LabelScan parseWith(
  LabelLexicon lexicon,
  List<OcrPage> pages, {
  Set<ScanField> filled = const {},
}) => LabelParser(lexicon).parse(pages, filled: filled, today: scanToday);
