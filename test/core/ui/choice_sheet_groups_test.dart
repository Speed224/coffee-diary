import 'package:coffee_diary/core/catalog/catalog_kind.dart';
import 'package:coffee_diary/core/catalog/catalog_labels.dart';
import 'package:coffee_diary/core/catalog/catalog_repository.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/ui/choice_sheet.dart';
import 'package:coffee_diary/core/ui/section_header.dart';
import 'package:coffee_diary/core/ui/tokens.dart';
import 'package:coffee_diary/features/settings/ui/settings_screen.dart';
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
  final it = lookupAppLocalizations(const Locale('it'));

  group('catalogGroupLabel', () {
    test('built-ins use the label of their wheel root', () {
      expect(catalogGroupLabel(en, _flavor('blueberry')), 'Fruity');
      expect(catalogGroupLabel(en, _flavor('berry')), 'Fruity');
      expect(catalogGroupLabel(en, _flavor('lemon')), 'Fruity');
      expect(catalogGroupLabel(en, _flavor('jasmine')), 'Floral');
    });

    test('a root is in its own group', () {
      expect(catalogGroupLabel(en, _flavor('fruity')), 'Fruity');
      expect(catalogGroupLabel(en, _flavor('sweet')), 'Sweet');
    });

    test('customs go under "Added by you" in both locales', () {
      expect(catalogGroupLabel(en, _custom('Zesty')), 'Added by you');
      expect(catalogGroupLabel(it, _custom('Zesty')), 'Aggiunti da te');
    });

    test('the Italian root label follows the locale', () {
      expect(
        catalogGroupLabel(it, _flavor('blueberry')),
        catalogLabel(it, _flavor('fruity')),
      );
    });

    test('every built-in flavor has a non-empty group in both locales', () {
      for (final key in CatalogKind.flavor.builtInKeys) {
        for (final l10n in [en, it]) {
          expect(
            catalogGroupLabel(l10n, _flavor(key)),
            isNotEmpty,
            reason: key,
          );
        }
      }
    });

    test('kinds without a tree have no group, built-in or custom', () {
      for (final kind in CatalogKind.values) {
        if (kind.builtInParents.isNotEmpty) continue;
        final builtIn = CatalogItem(
          id: 'x',
          kind: kind,
          builtInKey: kind.builtInKeys.first,
          label: null,
          createdAt: CatalogRepository.builtInTimestamp,
          updatedAt: CatalogRepository.builtInTimestamp,
        );
        final custom = CatalogItem(
          id: 'y',
          kind: kind,
          builtInKey: null,
          label: 'Mine',
          createdAt: CatalogRepository.builtInTimestamp,
          updatedAt: CatalogRepository.builtInTimestamp,
        );
        expect(catalogGroupLabel(en, builtIn), isNull, reason: kind.name);
        expect(catalogGroupLabel(en, custom), isNull, reason: kind.name);
      }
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

    testWidgets('a header appears once per run of the same group', (
      tester,
    ) async {
      useTallView(tester);
      await _open(tester, _Mode.multi, _options(en));
      expect(_headers(tester).toSet().length, _headers(tester).length);
    });

    testWidgets('Italian headers', (tester) async {
      useTallView(tester);
      await _open(
        tester,
        _Mode.multi,
        _options(it),
        locale: const Locale('it'),
      );
      expect(_headers(tester).last, 'Aggiunti da te');
      expect(_headers(tester), contains(catalogLabel(it, _flavor('fruity'))));
    });

    testWidgets('no groupOf: no headers at all', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMultiChoiceSheet<String>(
                context: context,
                title: 'Plain',
                options: const ['a', 'b'],
                selected: const [],
                labelOf: (s) => s,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byType(SectionHeader), findsNothing);
    });

    testWidgets('a null group gets no header and breaks the run', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPickSheet<String>(
                context: context,
                title: 'Plain',
                options: const ['x:1', 'x:2', 'none', 'y:1', 'x:3'],
                labelOf: (s) => s,
                groupOf: (s) => s.contains(':') ? s.split(':').first : null,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // x, (none), y, x again: one header per run.
      expect(_headers(tester), ['x', 'y', 'x']);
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

    testWidgets('a match in two groups keeps both headers in order', (
      tester,
    ) async {
      useTallView(tester);
      await _open(tester, _Mode.multi, _options(en));
      // "e" is in Blueberry, Lemon (fruity), Jasmine (floral), Zesty (custom).
      await tester.enterText(_inSheet(find.byType(TextField)), 'e');
      await tester.pumpAndSettle();
      expect(_headers(tester), ['Fruity', 'Floral', 'Added by you']);
    });

    testWidgets('searching matches customs only, header follows', (
      tester,
    ) async {
      useTallView(tester);
      await _open(tester, _Mode.multi, _options(en));
      await tester.enterText(_inSheet(find.byType(TextField)), 'zest');
      await tester.pumpAndSettle();
      expect(_headers(tester), ['Added by you']);
    });

    testWidgets('search is case-insensitive; clearing restores headers', (
      tester,
    ) async {
      useTallView(tester);
      await _open(tester, _Mode.multi, _options(en));
      final field = _inSheet(find.byType(TextField));
      await tester.enterText(field, 'JASM');
      await tester.pumpAndSettle();
      expect(_headers(tester), ['Floral']);
      await tester.enterText(field, '');
      await tester.pumpAndSettle();
      expect(_headers(tester), ['Fruity', 'Floral', 'Added by you']);
    });

    testWidgets('no match: no headers, no options', (tester) async {
      useTallView(tester);
      await _open(tester, _Mode.multi, _options(en));
      await tester.enterText(_inSheet(find.byType(TextField)), 'qqq');
      await tester.pumpAndSettle();
      expect(find.byType(SectionHeader), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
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

    testWidgets('multi: preselected items are checked under their group', (
      tester,
    ) async {
      useTallView(tester);
      await _open(
        tester,
        _Mode.multi,
        _options(en),
        selected: {_flavor('lemon')},
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.widgetWithText(CheckboxListTile, 'Lemon'),
            )
            .value,
        isTrue,
      );
    });

    testWidgets('single: tapping an option returns it', (tester) async {
      useTallView(tester);
      final out = <Object?>[];
      await _open(tester, _Mode.single, _options(en), result: out);
      expect(find.byType(SectionHeader), findsWidgets);
      await tester.tap(
        find.widgetWithText(RadioListTile<CatalogItem>, 'Lemon'),
      );
      await tester.pumpAndSettle();
      final picked = out.single! as ({CatalogItem value});
      expect(picked.value.builtInKey, 'lemon');
    });

    testWidgets('pick: plain tiles under headers, returns the tapped one', (
      tester,
    ) async {
      useTallView(tester);
      final out = <Object?>[];
      await _open(tester, _Mode.pick, _options(en), result: out);
      expect(find.byType(RadioListTile<CatalogItem>), findsNothing);
      expect(_headers(tester), isNotEmpty);
      await tester.tap(find.widgetWithText(ListTile, 'Zesty'));
      await tester.pumpAndSettle();
      final picked = out.single! as ({CatalogItem value});
      expect(picked.value.label, 'Zesty');
    });

    testWidgets('phone size: grouped sheet with search fits, no overflow', (
      tester,
    ) async {
      usePhoneView(tester);
      await _open(tester, _Mode.multi, _options(en));
      expect(tester.takeException(), isNull);
      final search = _inSheet(find.byType(TextField));
      expect(search, findsOneWidget);
      // The search field sits in the lower half (thumb zone).
      expect(tester.getTopLeft(search).dy, greaterThan(640 / 2));
      await tester.enterText(search, 'jas');
      await tester.pumpAndSettle();
      expect(find.text('Jasmine').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('section header alignment', () {
    Finder headerText(String title) => find.descendant(
      of: find.byType(SectionHeader),
      matching: find.text(title),
    );

    testWidgets('start-aligned in the sheet at 360 dp (LTR)', (tester) async {
      usePhoneView(tester);
      await _open(tester, _Mode.multi, _options(en));
      final sheet = tester.getRect(find.byType(BottomSheet));
      final title = _headers(tester).first;
      expect(
        tester.getTopLeft(headerText(title)).dx,
        closeTo(sheet.left + Spacing.m, 1e-6),
      );
    });

    testWidgets('start-aligned in the sheet at 360 dp (RTL)', (tester) async {
      usePhoneView(tester);
      await _open(
        tester,
        _Mode.multi,
        _options(en),
        textDirection: TextDirection.rtl,
      );
      final sheet = tester.getRect(find.byType(BottomSheet));
      final title = _headers(tester).first;
      expect(
        tester.getTopRight(headerText(title)).dx,
        closeTo(sheet.right - Spacing.m, 1e-6),
      );
    });

    testWidgets('Settings sections are start-aligned too', (tester) async {
      usePhoneView(tester);
      await pumpApp(tester, const SettingsScreen());
      final first = find.byType(SectionHeader).first;
      final title = tester.widget<SectionHeader>(first).title;
      expect(tester.getTopLeft(headerText(title)).dx, Spacing.m);
      for (final h in tester.widgetList<SectionHeader>(
        find.byType(SectionHeader),
      )) {
        expect(tester.getTopLeft(headerText(h.title)).dx, Spacing.m);
      }
    });

    testWidgets('Settings sections in RTL hug the right edge', (tester) async {
      usePhoneView(tester);
      await pumpApp(
        tester,
        const SettingsScreen(),
        textDirection: TextDirection.rtl,
      );
      for (final h in tester.widgetList<SectionHeader>(
        find.byType(SectionHeader),
      )) {
        expect(tester.getTopRight(headerText(h.title)).dx, 360 - Spacing.m);
      }
    });
  });

  group('Italian flavor labels in the grouped sheet', () {
    testWidgets('brownRoast and skunky are translated', (tester) async {
      useTallView(tester);
      await _open(
        tester,
        _Mode.multi,
        sortCatalog([_flavor('brownRoast'), _flavor('skunky')], it),
        locale: const Locale('it'),
      );
      expect(_inSheet(find.text('Tostato bruno')), findsOneWidget);
      expect(_inSheet(find.text('Odore di puzzola')), findsOneWidget);
      expect(_inSheet(find.text('brownRoast')), findsNothing);
      expect(_inSheet(find.text('skunky')), findsNothing);
    });
  });
}
