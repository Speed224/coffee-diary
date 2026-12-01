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

    for (final bad in ['abc', '1:75']) {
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
  });

  group('extra validator', () {});

  group('DurationController', () {});

  group('Italian', () {});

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
