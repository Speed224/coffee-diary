import 'package:coffee_diary/core/equipment/method_icon.dart';
import 'package:coffee_diary/core/equipment/method_icon_view.dart';
import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/sync/sync_targets.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_db.dart';
import '../../helpers/transfer.dart';

void main() {
  group('methodEmoji (the shared validation, ADR-0048)', () {
    test('accepts one emoji, ZWJ sequences, flags, skin tones, keycaps', () {
      for (final e in [
        '☕',
        '🫖',
        '👩‍🍳',
        '👨‍👩‍👧‍👦',
        '🇮🇹',
        '👍🏽',
        '1️⃣',
        '♨️',
      ]) {
        expect(methodEmoji(e), e, reason: e);
      }
      expect(methodEmoji('  ☕ '), '☕');
    });

    test('refuses two emoji, letters, digits, blanks and long text', () {
      for (final e in [
        '☕☕',
        '🇮🇹🇫🇷',
        'a',
        'A',
        '7',
        'ab',
        '#',
        '',
        '  ',
        '☕a',
      ]) {
        expect(methodEmoji(e), isNull, reason: e);
      }
      expect('👨‍👩‍👧‍👦'.length, lessThanOrEqualTo(maxMethodEmojiLength));
      expect(methodEmoji('👨‍👩‍👧‍👦' * 2), isNull);
    });
  });

  group('methodEmoji edge cases', () {
    test('a flag needs exactly two regional indicators', () {
      expect(methodEmoji('\u{1F1EE}'), isNull);
      expect(methodEmoji('\u{1F1EE}\u{1F1F9}'), '🇮🇹');
    });

    test('a keycap needs a base of 0-9, # or *', () {
      expect(methodEmoji('#\u{FE0F}\u{20E3}'), isNotNull);
      expect(methodEmoji('*\u{20E3}'), isNotNull);
      expect(methodEmoji('a\u{20E3}'), isNull);
      expect(methodEmoji('\u{20E3}'), isNull);
      expect(methodEmoji('☕\u{20E3}'), isNull);
    });

    test('(c), (tm) and !! are emoji only with VS16', () {
      for (final c in ['\u{A9}', '\u{2122}', '\u{203C}']) {
        expect(methodEmoji(c), isNull, reason: c);
        expect(methodEmoji('$c\u{FE0F}'), '$c\u{FE0F}', reason: c);
      }
    });

    test('combining marks and lone modifiers are not emoji', () {
      expect(methodEmoji('☕\u{301}'), isNull);
      expect(methodEmoji('☕\u{20DD}'), isNull);
      expect(methodEmoji('\u{1F3FD}'), isNull);
      expect(methodEmoji('\u{FE0F}'), isNull);
      expect(methodEmoji('👍\u{1F3FD}'), isNotNull);
    });
  });

  group('MethodIconValue.parse', () {
    test('library names keep their icon; unknown and null fall back', () {
      expect(MethodIconValue.parse('kettle'), MethodIcon.kettle);
      expect(MethodIconValue.parse('outdoors'), MethodIcon.outdoors);
      expect(MethodIconValue.parse('aFutureIcon'), MethodIcon.cup);
      expect(MethodIconValue.parse(null), MethodIcon.cup);
    });

    test('emoji values round-trip; bad ones fall back to the cup', () {
      final chef = MethodIconValue.parse('emoji:👩‍🍳');
      expect(chef, isA<MethodEmoji>());
      expect((chef as MethodEmoji).emoji, '👩‍🍳');
      expect(chef.stored, 'emoji:👩‍🍳');
      expect(
        MethodIconValue.parse(MethodIcon.siphon.stored),
        MethodIcon.siphon,
      );
      expect(MethodIconValue.parse('emoji:ab'), MethodIcon.cup);
      expect(MethodIconValue.parse('emoji:'), MethodIcon.cup);
    });

    test('the library keeps the first 8 names and has unique glyphs', () {
      expect(MethodIcon.values.take(8).map((i) => i.name), [
        'cup',
        'pourOver',
        'machine',
        'press',
        'siphon',
        'kettle',
        'drop',
        'cold',
      ]);
      expect(MethodIcon.values.length, inInclusiveRange(25, 30));
      expect(
        MethodIcon.values.map((i) => i.glyph).toSet(),
        hasLength(MethodIcon.values.length),
      );
    });
  });

  test('every library icon has a name in English and Italian', () async {
    for (final locale in ['en', 'it']) {
      final l10n = await AppLocalizations.delegate.load(Locale(locale));
      for (final icon in MethodIcon.values) {
        expect(
          l10n.methodIconName(icon.name),
          isNotEmpty,
          reason: '$locale ${icon.name}',
        );
      }
    }
  });

  group('import and sync', () {
    setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

    test('normalizeMethodIcon cleans emoji, keeps everything else', () {
      expect(normalizeMethodIcon('emoji: ☕ '), 'emoji:☕');
      expect(normalizeMethodIcon('emoji:☕☕'), 'emoji:☕☕');
      expect(normalizeMethodIcon('aFutureIcon'), 'aFutureIcon');
      expect(normalizeMethodIcon(null), isNull);
    });

    test('an emoji and an unknown name survive export and import', () async {
      final source = createTestDb();
      final fx = Fixtures(source);
      await fx.method(name: 'Chef', icon: 'emoji:👩‍🍳');
      await fx.method(name: 'Future', icon: 'aFutureIcon');
      await fx.method(name: 'Tea', icon: 'emoji:☕');
      final text = await exportText(source);
      expect(text, contains('"icon":"emoji:👩‍🍳"'));

      final target = createTestDb();
      await replaceWith(
        target,
        text.replaceFirst('"icon":"emoji:☕"', '"icon":"emoji: ☕ "'),
      );
      final icons = {
        for (final m in await target.select(target.brewMethods).get())
          m.name: m.icon,
      };
      expect(icons['Chef'], 'emoji:👩‍🍳');
      expect(icons['Future'], 'aFutureIcon');
      expect(icons['Tea'], 'emoji:☕');
      expect(await exportText(target), text);
    });

    test('the sync record check accepts emoji and unknown names', () {
      final check = syncTargets
          .singleWhere((t) => t.key == 'methods')
          .recordCheck!;
      Map<String, Object?> record(Object? icon) => {
        'icon': icon,
        'fields': ['dose'],
      };
      check(record('emoji:👩‍🍳'));
      check(record('aFutureIcon'));
      check(record('pourOver'));
      expect(() => check(record(null)), throwsArgumentError);
      expect(() => check(record('')), throwsArgumentError);
    });
  });

  group('MethodIconView', () {
    testWidgets('draws a library icon as an Icon, an emoji as text', (
      tester,
    ) async {
      await pumpApp(
        tester,
        Column(
          children: [
            const MethodIconView(MethodIcon.kettle, size: 32),
            MethodIconView(MethodIconValue.parse('emoji:🫖'), size: 32),
          ],
        ),
      );
      final icon = tester.widget<Icon>(find.byType(Icon));
      expect(icon.icon, MethodIcon.kettle.glyph);
      expect(icon.size, 32);
      expect(find.text('🫖'), findsOneWidget);
      // Same box for both; the emoji keeps its own colours (no tint).
      expect(
        tester.getSize(find.byType(MethodIconView).last),
        const Size(32, 32),
      );
      expect(tester.widget<Text>(find.text('🫖')).style?.color, isNull);
    });
  });
}
