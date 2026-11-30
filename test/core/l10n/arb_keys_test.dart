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
    for (final k in _messageKeys(en)) {
      expect((en['@$k'] as Map?)?['description'], isNotNull, reason: k);
    }
    final it = _arb('app_it.arb');
    for (final k in _messageKeys(it)) {
      expect((it[k] as String).trim(), isNotEmpty, reason: k);
    }
  });

  Widget probe(void Function(BuildContext) grab) => Builder(
    builder: (c) {
      grab(c);
      return const Scaffold();
    },
  );

  testWidgets('Material labels are Italian under it', (tester) async {
    late BuildContext ctx;
    await pumpApp(tester, probe((c) => ctx = c), locale: const Locale('it'));
    expect(MaterialLocalizations.of(ctx).cancelButtonLabel, 'Annulla');
    expect(MaterialLocalizations.of(ctx).okButtonLabel, 'OK');
    expect(ctx.l10n.languageNativeName, 'Italiano');
  });
}
