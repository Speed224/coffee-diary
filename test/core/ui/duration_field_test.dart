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
      '1:02:03': const Duration(hours: 1, minutes: 2, seconds: 3),
      '48:00:00': const Duration(hours: 48),
    };
    for (final e in cases.entries) {
      testWidgets('"${e.key}" is valid', (tester) async {
        final c = await _pump(tester);
        expect(await _type(tester, e.key), isTrue);
        expect(c.duration, e.value);
      });
    }

    testWidgets('"1:75" is a format error; letters are dropped', (
      tester,
    ) async {
      final c = await _pump(tester);
      expect(await _type(tester, '1:75'), isFalse);
      expect(find.text('Use m:ss or h:mm:ss'), findsOneWidget);
      expect(c.duration, isNull);
      expect(await _type(tester, 'abc'), isTrue);
      expect(c.text, isEmpty);
    });

    testWidgets('more than 48 h cannot be typed', (tester) async {
      final c = await _pump(tester);
      expect(await _type(tester, '48:00:00'), isTrue);
      expect(await _type(tester, '48:00:01'), isTrue, reason: 'refused');
      expect(c.text, '48:00:00');
      expect(await _type(tester, '2000:00'), isFalse, reason: 'kept as typed');
      expect(find.text('Use m:ss or h:mm:ss'), findsOneWidget);
      expect(await _type(tester, '999:00'), isTrue, reason: '16.65 h');
      expect(c.duration, const Duration(minutes: 999));
    });

    testWidgets('number keyboard; typing 316 gives 3:16', (tester) async {
      final c = await _pump(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.keyboardType, TextInputType.number);
      await tester.showKeyboard(find.byType(TextField));
      for (final digit in ['3', '1', '6']) {
        tester.testTextInput.enterText('${c.text}$digit');
        await tester.pump();
      }
      expect(find.text('3:16'), findsOneWidget);
      expect(c.duration, const Duration(minutes: 3, seconds: 16));
      expect(c.selection, const TextSelection.collapsed(offset: 4));
    });
  });

  group('DurationInputFormatter', () {
    const formatter = DurationInputFormatter();
    test('unchanged text keeps composing and selection', () {
      const typed = TextEditingValue(
        text: '1:23',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 4),
      );
      final out = formatter.formatEditUpdate(const TextEditingValue(), typed);
      expect(out, same(typed));
    });

    TextEditingValue value(String text) => TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    // Types [keys] one at a time at the end; '<' is backspace.
    List<String> type(String keys, {String from = ''}) {
      var current = value(from);
      final shown = <String>[];
      for (final key in keys.split('')) {
        final text = current.text;
        final next = key == '<'
            ? (text.isEmpty ? '' : text.substring(0, text.length - 1))
            : '$text$key';
        current = formatter.formatEditUpdate(current, value(next));
        expect(
          current.selection,
          TextSelection.collapsed(offset: current.text.length),
          reason: 'caret at the end',
        );
        shown.add(current.text);
      }
      return shown;
    }

    final table = <String, List<String>>{
      '3': ['3'],
      '31': ['3', '31'],
      '316': ['3', '31', '3:16'],
      '1205': ['1', '12', '1:20', '12:05'],
      '10000': ['1', '10', '1:00', '10:00', '1:00:00'],
      '0030': ['0', '00', '0:03', '0:30'],
      '316<<': ['3', '31', '3:16', '31', '3'],
      '1205<': ['1', '12', '1:20', '12:05', '1:20'],
      '3.16': ['3', '3:', '3:1', '3:16'],
      '3,16': ['3', '3:', '3:1', '3:16'],
      '3:16': ['3', '3:', '3:1', '3:16'],
      '3,<16': ['3', '3:', '3', '31', '3:16'],
      '3a1x6': ['3', '3', '31', '31', '3:16'],
      // Seven digits and over 48 h are refused.
      '1000000': [
        '1',
        '10',
        '1:00',
        '10:00',
        '1:00:00',
        '10:00:00',
        '10:00:00',
      ],
      '480001': ['4', '48', '4:80', '48:00', '4:80:00', '4:80:00'],
    };
    for (final e in table.entries) {
      test('typing "${e.key}"', () => expect(type(e.key), e.value));
    }

    test('pasting', () {
      String paste(String text, {String over = ''}) =>
          formatter.formatEditUpdate(value(over), value(text)).text;
      expect(paste('3,16'), '3:16');
      expect(paste('3.16'), '3:16');
      expect(paste('316'), '3:16');
      expect(paste('1:02:03'), '1:02:03');
      expect(paste('2,30', over: '3:16'), '2:30');
      expect(paste('10:5', over: '3:16'), '10:5', reason: 'kept as typed');
      expect(paste('1', over: '3:16'), '1');
      expect(paste('49:00:00', over: '3:16'), '3:16', reason: 'over 48 h');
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

    testWidgets('accent paints label, icon and outline green; without it '
        'the theme stays (light and dark)', (tester) async {
      for (final brightness in Brightness.values) {
        await pumpAccent(tester, accent: true, brightness: brightness);
        final context = tester.element(find.byType(TextFormField));
        final scheme = Theme.of(context).colorScheme;
        final soft = Theme.of(context).extension<AppColors>()!.tertiaryOutline;
        var decoration = tester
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
        expect(
          tester.widget<Icon>(find.byIcon(Icons.local_florist_outlined)).color,
          scheme.tertiary,
        );

        await pumpAccent(tester, accent: false, brightness: brightness);
        decoration = tester
            .widget<InputDecorator>(find.byType(InputDecorator))
            .decoration;
        expect(decoration.labelStyle, isNull);
        expect(
          (decoration.enabledBorder! as OutlineInputBorder).borderSide.color,
          scheme.outline,
        );
      }
    });
  });
}
