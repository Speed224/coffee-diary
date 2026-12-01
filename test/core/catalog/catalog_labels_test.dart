import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_labels.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

CatalogItem _builtIn(CatalogKind kind, String key) => CatalogItem(
  id: CatalogRepository.builtInId(kind, key),
  kind: kind,
  builtInKey: key,
  label: null,
  createdAt: CatalogRepository.builtInTimestamp,
  updatedAt: CatalogRepository.builtInTimestamp,
);

CatalogItem _custom(CatalogKind kind, String label) => CatalogItem(
  id: 'custom-$label',
  kind: kind,
  builtInKey: null,
  label: label,
  createdAt: CatalogRepository.builtInTimestamp,
  updatedAt: CatalogRepository.builtInTimestamp,
);

void main() {
  const locales = [Locale('en'), Locale('it')];

  group('built-in labels', () {
    for (final locale in locales) {
      test('every key of every kind has a real label in $locale', () {
        final l10n = lookupAppLocalizations(locale);
        for (final kind in CatalogKind.values) {
          for (final key in kind.builtInKeys) {
            final label = catalogBuiltInLabel(l10n, kind, key);
            expect(label, isNotEmpty, reason: '${kind.name}/$key');
            // The fallback returns the raw key, which would hide a gap.
            final raw = switch (kind) {
              CatalogKind.origin => l10n.catalogOrigin(key),
              CatalogKind.process => l10n.catalogProcess(key),
              CatalogKind.roastLevel => l10n.catalogRoastLevel(key),
              CatalogKind.variety => l10n.catalogVariety(key),
              CatalogKind.flavor => l10n.catalogFlavor(key),
            };
            expect(raw, isNotEmpty, reason: 'ARB case ${kind.name}/$key');
          }
        }
      });

      test('every kind has a title in $locale', () {
        final l10n = lookupAppLocalizations(locale);
        for (final kind in CatalogKind.values) {
          expect(catalogKindTitle(l10n, kind), isNotEmpty);
        }
      });
    }

    test('unknown keys fall back to the raw key', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      for (final kind in CatalogKind.values) {
        expect(catalogBuiltInLabel(l10n, kind, 'nope'), 'nope');
      }
    });

    test('labels are localized', () {
      final en = lookupAppLocalizations(const Locale('en'));
      final it = lookupAppLocalizations(const Locale('it'));
      expect(catalogBuiltInLabel(en, CatalogKind.origin, 'ET'), 'Ethiopia');
      expect(catalogBuiltInLabel(it, CatalogKind.origin, 'ET'), 'Etiopia');
    });

    test('catalogLabel uses the typed text for custom values', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      expect(
        catalogLabel(l10n, _custom(CatalogKind.process, 'Lactic')),
        'Lactic',
      );
      expect(
        catalogLabel(l10n, _builtIn(CatalogKind.process, 'washed')),
        'Washed',
      );
    });
  });

  group('sortCatalog', () {
    final l10n = lookupAppLocalizations(const Locale('en'));

    test('empty list stays empty', () {
      expect(sortCatalog(const [], l10n), isEmpty);
    });

    test('roast levels keep light-to-dark order, customs last', () {
      final items = [
        _custom(CatalogKind.roastLevel, 'Aaa'),
        _builtIn(CatalogKind.roastLevel, 'dark'),
        _builtIn(CatalogKind.roastLevel, 'light'),
        _builtIn(CatalogKind.roastLevel, 'medium'),
      ];
      final sorted = sortCatalog(items, l10n);
      expect(
        [for (final i in sorted) catalogLabel(l10n, i)],
        ['Light', 'Medium', 'Dark', 'Aaa'],
      );
    });

    test('other kinds sort by label, case-insensitively', () {
      final items = [
        _builtIn(CatalogKind.process, 'washed'),
        _custom(CatalogKind.process, 'anaerobic lactic'),
        _builtIn(CatalogKind.process, 'natural'),
        _builtIn(CatalogKind.process, 'honey'),
      ];
      final labels = [
        for (final i in sortCatalog(items, l10n)) catalogLabel(l10n, i),
      ];
      expect(labels, ['anaerobic lactic', 'Honey', 'Natural', 'Washed']);
    });

    test('origins follow production, custom ones come after A-Z', () {
      final it = lookupAppLocalizations(const Locale('it'));
      final items = [
        _builtIn(CatalogKind.origin, 'AU'),
        _custom(CatalogKind.origin, 'Zeta'),
        _builtIn(CatalogKind.origin, 'ET'),
        _custom(CatalogKind.origin, 'Alfa'),
        _builtIn(CatalogKind.origin, 'BR'),
        _builtIn(CatalogKind.origin, 'CO'),
      ];
      final labels = [
        for (final i in sortCatalog(items, it)) catalogLabel(it, i),
      ];
      expect(labels, [
        'Brasile',
        'Colombia',
        'Etiopia',
        'Australia',
        'Alfa',
        'Zeta',
      ]);
    });

    test('the origin order lists every built-in origin once', () {
      final keys = CatalogKind.origin.builtInKeys;
      expect(keys, hasLength(47));
      expect(keys.toSet(), hasLength(47));
      expect(keys.take(3), ['BR', 'VN', 'CO']);
      expect(keys.last, 'AU');
    });

    test('does not mutate the input', () {
      final items = [
        _builtIn(CatalogKind.process, 'washed'),
        _builtIn(CatalogKind.process, 'honey'),
      ];
      sortCatalog(items, l10n);
      expect(items.first.builtInKey, 'washed');
    });
  });
}
