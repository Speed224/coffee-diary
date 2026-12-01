import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_labels.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/ui/choice_sheet.dart';
import 'package:coffee_diary/core/ui/section_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

CatalogItem _flavor(String key) => CatalogItem(
  id: CatalogRepository.builtInId(CatalogKind.flavor, key),
  kind: CatalogKind.flavor,
  builtInKey: key,
  label: null,
  createdAt: CatalogRepository.builtInTimestamp,
  updatedAt: CatalogRepository.builtInTimestamp,
);

CatalogItem _custom(String label) => CatalogItem(
  id: 'custom-$label',
  kind: CatalogKind.flavor,
  builtInKey: null,
  label: label,
  createdAt: CatalogRepository.builtInTimestamp,
  updatedAt: CatalogRepository.builtInTimestamp,
);

/// Options as the pickers build them: wheel order, customs last.
List<CatalogItem> _options(AppLocalizations l10n) => sortCatalog([
  _custom('Zesty'),
  _flavor('jasmine'),
  _flavor('blueberry'),
  _flavor('lemon'),
  _flavor('berry'),
], l10n);

List<String> _headers(WidgetTester tester) => [
  for (final h in tester.widgetList<SectionHeader>(find.byType(SectionHeader)))
    h.title,
];

Finder _inSheet(Finder f) =>
    find.descendant(of: find.byType(BottomSheet), matching: f);

enum _Mode { single, multi, pick }

Future<Object?> _open(
  WidgetTester tester,
  _Mode mode,
  List<CatalogItem> options, {
  Locale locale = const Locale('en'),
  Set<CatalogItem> selected = const {},
  List<Object?>? result,
  bool searchable = true,
  TextDirection? textDirection,
}) async {
  final db = await pumpApp(
    tester,
    Scaffold(
      body: Builder(
        builder: (context) {
          final l10n = context.l10n;
          String? groupOf(CatalogItem i) => catalogGroupLabel(l10n, i);
          String labelOf(CatalogItem i) => catalogLabel(l10n, i);
          return TextButton(
            onPressed: () async {
              final out = switch (mode) {
                _Mode.single => await showChoiceSheet<CatalogItem>(
                  context: context,
                  title: 'Flavor',
                  options: options,
                  selected: options.first,
                  labelOf: labelOf,
                  searchable: searchable,
                  groupOf: groupOf,
                ),
                _Mode.multi => await showMultiChoiceSheet<CatalogItem>(
                  context: context,
                  title: 'Flavor',
                  options: options,
                  selected: selected.toList(),
                  labelOf: labelOf,
                  searchable: searchable,
                  groupOf: groupOf,
                ),
                _Mode.pick => await showPickSheet<CatalogItem>(
                  context: context,
                  title: 'Flavor',
                  options: options,
                  labelOf: labelOf,
                  searchable: searchable,
                  groupOf: groupOf,
                ),
              };
              result?.add(out);
            },
            child: const Text('open'),
          );
        },
      ),
    ),
    locale: locale,
    textDirection: textDirection,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return db;
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  group('catalogGroupLabel', () {
    test('built-ins use the label of their wheel root', () {
      expect(catalogGroupLabel(en, _flavor('blueberry')), 'Fruity');
      expect(catalogGroupLabel(en, _flavor('berry')), 'Fruity');
      expect(catalogGroupLabel(en, _flavor('lemon')), 'Fruity');
      expect(catalogGroupLabel(en, _flavor('jasmine')), 'Floral');
    });
  });

  group('grouped sheet headers', () {
    testWidgets('multi: headers follow the wheel order, customs last', (
      tester,
    ) async {
      useTallView(tester);
      await _open(tester, _Mode.multi, _options(en));
      // Wheel order: fruity, floral; customs are filed last.
      expect(_headers(tester), ['Fruity', 'Floral', 'Added by you']);
      double top(String t) => tester.getTopLeft(find.text(t)).dy;
      // Each option sits below its header and above the next one.
      expect(top('Fruity'), lessThan(top('Berry')));
      expect(top('Lemon'), lessThan(top('Floral')));
      expect(top('Floral'), lessThan(top('Jasmine')));
      expect(top('Jasmine'), lessThan(top('Added by you')));
      expect(top('Added by you'), lessThan(top('Zesty')));
    });
  });

  group('search across groups', () {
    testWidgets('filtering hides the groups that have no match', (
      tester,
    ) async {
      useTallView(tester);
      await _open(tester, _Mode.multi, _options(en));
      await tester.enterText(_inSheet(find.byType(TextField)), 'ber');
      await tester.pumpAndSettle();
      expect(_headers(tester), ['Fruity']);
      expect(find.text('Berry'), findsOneWidget);
      expect(find.text('Blueberry'), findsOneWidget);
      expect(find.text('Jasmine'), findsNothing);
      expect(find.text('Zesty'), findsNothing);
    });
  });

  group('selection in grouped sheets', () {
    testWidgets('multi: picks across groups, returned in option order', (
      tester,
    ) async {
      useTallView(tester);
      final out = <Object?>[];
      await _open(tester, _Mode.multi, _options(en), result: out);
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Zesty'));
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Jasmine'));
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Berry'));
      await tester.pump();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      final labels = [
        for (final i in out.single! as List<CatalogItem>) catalogLabel(en, i),
      ];
      expect(labels, ['Berry', 'Jasmine', 'Zesty']);
    });
  });

  group('section header alignment', () {});

  group('Italian flavor labels in the grouped sheet', () {});
}
