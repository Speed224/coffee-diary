import 'dart:convert';
import 'dart:io';

import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

Map<String, Object?> _arb(String name) =>
    jsonDecode(File('lib/core/l10n/$name').readAsStringSync())
        as Map<String, Object?>;

Set<String> _messageKeys(Map<String, Object?> arb) =>
    arb.keys.where((k) => !k.startsWith('@')).toSet();

void main() {
  test('EN and IT have the same message keys', () {
    final en = _messageKeys(_arb('app_en.arb'));
    final it = _messageKeys(_arb('app_it.arb'));
    expect(it.difference(en), isEmpty, reason: 'only in IT');
    expect(en.difference(it), isEmpty, reason: 'only in EN');
  });

  test('every EN key has a description and no IT value is empty', () {
    final en = _arb('app_en.arb');
    for (final k in _messageKeys(en).where((k) => k != '@@locale')) {
      if (k == '@@locale') continue;
      expect((en['@$k'] as Map?)?['description'], isNotNull, reason: k);
    }
    final it = _arb('app_it.arb');
    for (final k in _messageKeys(it)) {
      if (k == '@@locale') continue;
      expect((it[k] as String).trim(), isNotEmpty, reason: k);
    }
  });

  test('supported locales include en and it', () {
    expect(
      AppLocalizations.supportedLocales.map((l) => l.languageCode),
      containsAll(['en', 'it']),
    );
  });

  for (final lang in ['en', 'it']) {
    testWidgets('plural and units render under $lang', (tester) async {
      late AppLocalizations l;
      await pumpApp(
        tester,
        Builder(
          builder: (c) {
            l = c.l10n;
            return const Scaffold();
          },
        ),
        locale: Locale(lang),
      );
      expect(l.unitGrams(50), contains('50'));
      expect(l.durationMinutesOrOff(0), isNot(contains('0')));
      expect(l.durationMinutesOrOff(15), contains('15'));
    });
  }

  testWidgets('Material labels are Italian under it and English under en', (
    tester,
  ) async {
    late BuildContext ctx;
    Widget probe() => Builder(
      builder: (c) {
        ctx = c;
        return const Scaffold();
      },
    );
    await pumpApp(tester, probe(), locale: const Locale('en'));
    expect(MaterialLocalizations.of(ctx).cancelButtonLabel, 'Cancel');
    expect(ctx.l10n.languageNativeName, 'English');

    await pumpApp(tester, probe(), locale: const Locale('it'));
    await tester.pumpAndSettle();
    expect(MaterialLocalizations.of(ctx).cancelButtonLabel, isNot('Cancel'));
    expect(MaterialLocalizations.of(ctx).cancelButtonLabel, 'Annulla');
    expect(MaterialLocalizations.of(ctx).okButtonLabel, 'OK');
    expect(ctx.l10n.languageNativeName, 'Italiano');
  });

  testWidgets('a dialog shows Italian Material buttons under it', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () => showDatePicker(
              context: c,
              firstDate: DateTime(2020),
              lastDate: DateTime(2030),
              initialDate: DateTime(2025),
            ),
            child: const Text('open'),
          ),
        ),
      ),
      locale: const Locale('it'),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Annulla'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
  });
}
