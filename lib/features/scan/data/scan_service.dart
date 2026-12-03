import 'package:drift/drift.dart' show GeneratedColumn;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/catalog/catalog_kind.dart';
import '../../../core/catalog/catalog_providers.dart';
import '../../../core/catalog/catalog_repository.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/database_provider.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/platform/text_recognizer.dart';
import '../../../core/stock/altitude.dart';
import 'label_lexicon.dart';
import 'label_lexicon_builder.dart';
import 'label_parser.dart';
import 'ocr_pages.dart';
import 'scan_models.dart';

/// Reads bag labels: on-device OCR, then the catalog-driven parser in an
/// isolate (ADR-0024).
class ScanService {
  /// Creates the service; [l10ns] are the locales whose built-in labels the
  /// lexicon knows.
  ScanService({
    required this._db,
    required this._catalog,
    required TextRecognizer ocr,
    required this._l10ns,
  }) : _pages = OcrPages(ocr);

  final AppDatabase _db;
  final CatalogRepository _catalog;
  final List<AppLocalizations> _l10ns;
  final OcrPages _pages;
  LabelLexicon? _lexicon;

  Future<LabelLexicon> _lexiconOf() async {
    final cached = _lexicon;
    if (cached != null) return cached;
    final items = <CatalogItem>[
      for (final kind in CatalogKind.values)
        ...await _catalog.watch(kind).first,
    ];
    // The known names (ADR-0045): every coffee's roaster and name,
    // archived coffees too.
    Future<List<String>> distinct(GeneratedColumn<String> column) async => [
      for (final row
          in await (_db.selectOnly(_db.coffees, distinct: true)
                ..addColumns([column])
                ..where(column.isNotNull()))
              .get())
        if (row.read(column) case final String text) text,
    ];
    final built = buildLabelLexicon(
      items: items,
      l10ns: _l10ns,
      roasters: await distinct(_db.coffees.roaster),
      names: await distinct(_db.coffees.name),
    );
    return _lexicon = built;
  }

  /// Recognizes [images] (front first; pages are cached by path) and parses
  /// them. Throws [OcrException].
  Future<LabelScan> read(
    List<String> images, {
    Set<ScanField> filled = const {},
  }) async {
    final pages = await _pages.read(images);
    return parseLabelInIsolate(await _lexiconOf(), pages, filled: filled);
  }

  /// Builds the prefill of the [chosen] suggestions; new values are created
  /// as custom catalog items (an existing one is reused).
  Future<CoffeePrefill> accept(
    Iterable<ScanSuggestion> chosen, {
    String? notes,
    BagFacts? bag,
    Altitude? altitude,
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
      altitude: altitude,
    );
  }

  /// Frees the recognizer.
  Future<void> dispose() => _pages.release();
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
