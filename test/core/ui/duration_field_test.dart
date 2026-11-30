import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/ui/duration_field.dart';
import 'package:coffee_diary/core/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

final _formKey = GlobalKey<FormState>();

Future<DurationController> _pump(
  WidgetTester tester, {
  Duration? initial,
  bool required = false,
  String? Function(Duration?)? validator,
  String? locale,
}) async {
  final c = DurationController(initial: initial);
  addTearDown(c.dispose);
  await pumpApp(
    tester,
    Scaffold(
      body: Form(
        key: _formKey,
        child: DurationField(
          label: 'Total time',
          controller: c,
          required: required,
          validator: validator,
        ),
      ),
    ),
    locale: locale == null ? null : Locale(locale),
  );
  return c;
}

Future<bool> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextFormField), text);
  await tester.pump();
  final valid = _formKey.currentState!.validate();
  await tester.pump();
  return valid;
}

void main() {
  group('formats', () {
    final cases = {
      '1:30': const Duration(minutes: 1, seconds: 30),
      '0:05': const Duration(seconds: 5),
      '1:02:03': const Duration(hours: 1, minutes: 2, seconds: 3),
      '90': const Duration(seconds: 90),
      ' 45 ': const Duration(seconds: 45),
      '48:00:00': const Duration(hours: 48),
    };
    for (final e in cases.entries) {
      testWidgets('"${e.key}" is valid', (tester) async {
        final c = await _pump(tester);
        expect(await _type(tester, e.key), isTrue);
        expect(c.duration, e.value);
      });
    }

    for (final bad in ['abc', '1:75', '-5', '1:2:3:4', '1:60:00', '1.5']) {
      testWidgets('"$bad" is a format error', (tester) async {
        final c = await _pump(tester);
        expect(await _type(tester, bad), isFalse);
        expect(find.text('Use m:ss or h:mm:ss'), findsOneWidget);
        expect(c.duration, isNull);
      });
    }

    testWidgets('more than 48 h is rejected', (tester) async {
      await _pump(tester);
      expect(await _type(tester, '48:00:01'), isFalse);
      expect(find.text('At most 48 h'), findsOneWidget);
      expect(await _type(tester, '172801'), isFalse);
      expect(find.text('At most 48 h'), findsOneWidget);
      expect(await _type(tester, '2000:00'), isFalse, reason: 'four digits');
      expect(await _type(tester, '999:00'), isTrue, reason: '16.65 h');
    });

    testWidgets('empty is fine unless required', (tester) async {
      await _pump(tester);
      expect(await _type(tester, ''), isTrue);
    });

    testWidgets('required shows Required when empty', (tester) async {
      await _pump(tester, required: true);
      expect(await _type(tester, ''), isFalse);
      expect(find.text('Required'), findsOneWidget);
    });

    testWidgets('the hint is m:ss', (tester) async {
      await _pump(tester);
      expect(find.text('m:ss'), findsOneWidget);
    });
  });

  group('extra validator', () {
    testWidgets('gets the value, and null when empty', (tester) async {
      final seen = <Duration?>[];
      await _pump(
        tester,
        validator: (d) {
          seen.add(d);
          return d != null && d < const Duration(seconds: 10)
              ? 'Too short'
              : null;
        },
      );
      expect(await _type(tester, '0:05'), isFalse);
      expect(find.text('Too short'), findsOneWidget);
      expect(await _type(tester, '0:20'), isTrue);
      expect(await _type(tester, ''), isTrue);
      expect(seen.last, isNull);
      expect(seen.first, const Duration(seconds: 5));
    });

    testWidgets('is skipped for a malformed value', (tester) async {
      var calls = 0;
      await _pump(
        tester,
        validator: (_) {
          calls++;
          return 'never';
        },
      );
      await _type(tester, 'abc');
      expect(calls, 0);
      expect(find.text('never'), findsNothing);
    });
  });

  group('DurationController', () {
    test('empty without an initial value', () {
      final c = DurationController();
      addTearDown(c.dispose);
      expect(c.text, '');
      expect(c.duration, isNull);
    });

    test('initial is shown as m:ss and h:mm:ss', () {
      final a = DurationController(initial: const Duration(seconds: 95));
      final b = DurationController(initial: const Duration(seconds: 3725));
      addTearDown(a.dispose);
      addTearDown(b.dispose);
      expect(a.text, '1:35');
      expect(b.text, '1:02:05');
    });

    test('a sub-second initial survives while the text is unchanged', () {
      const initial = Duration(milliseconds: 28450);
      final c = DurationController(initial: initial);
      addTearDown(c.dispose);
      expect(c.text, '0:28');
      expect(c.duration, initial);
      c.text = '0:29';
      expect(c.duration, const Duration(seconds: 29));
      c.text = '0:28';
      expect(c.duration, initial, reason: 'text equals the formatted initial');
      c.text = '';
      expect(c.duration, isNull);
    });

    testWidgets('typing into the field replaces the sub-second value', (
      tester,
    ) async {
      final c = await _pump(
        tester,
        initial: const Duration(milliseconds: 1500),
      );
      expect(c.duration, const Duration(milliseconds: 1500));
      await tester.enterText(find.byType(TextFormField), '0:02');
      expect(c.duration, const Duration(seconds: 2));
    });
  });

  group('Italian', () {
    testWidgets('error texts are localized', (tester) async {
      await _pump(tester, locale: 'it', required: true);
      expect(await _type(tester, ''), isFalse);
      expect(find.text('Obbligatorio'), findsOneWidget);
      expect(await _type(tester, 'abc'), isFalse);
      expect(find.text('Usa m:ss oppure h:mm:ss'), findsOneWidget);
      expect(await _type(tester, '49:00:00'), isFalse);
      expect(find.text('Al massimo 48 ore'), findsOneWidget);
      expect(await _type(tester, '1:30'), isTrue);
    });
  });

  group('accent and icon', () {
    Future<void> pumpAccent(
      WidgetTester tester, {
      required bool accent,
      required Brightness brightness,
    }) async {
      final c = DurationController();
      addTearDown(c.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: brightness == Brightness.dark
              ? ThemeMode.dark
              : ThemeMode.light,
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: DurationField(
              label: 'Bloom',
              controller: c,
              icon: Icons.local_florist_outlined,
              accent: accent,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final brightness in Brightness.values) {
      testWidgets('accent paints label, icon and outline green '
          '(${brightness.name})', (tester) async {
        await pumpAccent(tester, accent: true, brightness: brightness);
        final context = tester.element(find.byType(TextFormField));
        final scheme = Theme.of(context).colorScheme;
        final soft = Theme.of(context).extension<AppColors>()!.tertiaryOutline;
        final decoration = tester
            .widget<InputDecorator>(find.byType(InputDecorator))
            .decoration;
        expect(decoration.labelStyle?.color, scheme.tertiary);
        expect(decoration.floatingLabelStyle?.color, scheme.tertiary);
        expect(
          (decoration.enabledBorder! as OutlineInputBorder).borderSide.color,
          soft,
        );
        expect(
          (decoration.focusedBorder! as OutlineInputBorder).borderSide.color,
          scheme.tertiary,
        );
        final icon = tester.widget<Icon>(
          find.byIcon(Icons.local_florist_outlined),
        );
        expect(icon.color, scheme.tertiary);
      });

      testWidgets('without accent the theme colors stay (${brightness.name})', (
        tester,
      ) async {
        await pumpAccent(tester, accent: false, brightness: brightness);
        final decoration = tester
            .widget<InputDecorator>(find.byType(InputDecorator))
            .decoration;
        expect(decoration.labelStyle, isNull);
        final context = tester.element(find.byType(TextFormField));
        final theme = Theme.of(context);
        expect(
          (decoration.enabledBorder! as OutlineInputBorder).borderSide.color,
          theme.colorScheme.outline,
        );
      });
    }
  });
}
