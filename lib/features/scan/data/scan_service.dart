import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/catalog/catalog_repository.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/database_provider.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/text_recognizer.dart';
import 'label_lexicon.dart';
import 'label_lexicon_builder.dart';
import 'label_parser.dart';
import 'scan_models.dart';

/// Reads bag labels: on-device OCR, then the catalog-driven parser in an
/// isolate (ADR-0024).
class ScanService {
  /// Creates the service; [l10ns] are the locales whose built-in labels the
  /// lexicon knows.
  ScanService({
    required this._db,
    required this._catalog,
    required this._ocr,
    required this._l10ns,
  });

  final AppDatabase _db;
  final CatalogRepository _catalog;
  final TextRecognizer _ocr;
  final List<AppLocalizations> _l10ns;
  final Map<String, OcrPage> _pages = {};
  LabelLexicon? _lexicon;

  Future<LabelLexicon> _lexiconOf() async {
    final cached = _lexicon;
    if (cached != null) return cached;
    final items = <CatalogItem>[
      for (final kind in CatalogKind.values)
        ...await _catalog.watch(kind).first,
    ];
    final roasterColumn = _db.coffees.roaster;
    final rows =
        await (_db.selectOnly(_db.coffees, distinct: true)
              ..addColumns([roasterColumn])
              ..where(roasterColumn.isNotNull()))
            .get();
    final built = buildLabelLexicon(
      items: items,
      l10ns: _l10ns,
      roasters: [
        for (final row in rows)
          if (row.read(roasterColumn) case final String name) name,
      ],
    );
    return _lexicon = built;
  }

  /// Recognizes [images] (front first; pages are cached by path) and parses
  /// them. Throws [OcrException].
  Future<LabelScan> read(
    List<String> images, {
    Set<ScanField> filled = const {},
  }) async {
    final pages = <OcrPage>[];
    for (final path in images) {
      var page = _pages[path];
      if (page == null) {
        page = await _ocr.recognize(path);
        _pages[path] = page;
        assert(() {
          debugPrint('OCR page $path: ${page!.toJson()}');
          return true;
        }());
      }
      pages.add(page);
    }
    return parseLabelInIsolate(await _lexiconOf(), pages, filled: filled);
  }

  /// Builds the prefill of the [chosen] suggestions; new values are created
  /// as custom catalog items (an existing one is reused).
  Future<CoffeePrefill> accept(
    Iterable<ScanSuggestion> chosen, {
    String? notes,
    BagFacts? bag,
  }) async {
    final texts = <ScanField, String>{};
    final ids = <CatalogKind, List<String>>{};
    for (final s in chosen) {
      final kind = s.field.kind;
      if (kind == null) {
        texts.putIfAbsent(s.field, () => s.text);
        continue;
      }
      final id = s.itemId ?? (await _catalog.createCustom(kind, s.text)).id;
      final list = ids.putIfAbsent(kind, () => []);
      if (!list.contains(id)) list.add(id);
    }
    return CoffeePrefill(
      texts: texts,
      itemIds: ids,
      notes: notes,
      bag: bag ?? const BagFacts(),
    );
  }

  /// Frees the recognizer.
  Future<void> dispose() => _ocr.release();
}

/// A service per review screen; the recognizer is released with it.
final scanServiceProvider = Provider.autoDispose<ScanService>((ref) {
  final service = ScanService(
    db: ref.watch(appDatabaseProvider),
    catalog: ref.watch(catalogRepositoryProvider),
    ocr: ref.watch(textRecognizerProvider),
    l10ns: [
      for (final locale in AppLocalizations.supportedLocales)
        lookupAppLocalizations(locale),
    ],
  );
  ref.onDispose(service.dispose);
  return service;
});
