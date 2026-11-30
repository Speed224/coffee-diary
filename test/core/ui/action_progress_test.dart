import 'dart:async';

import 'package:coffee_diary/core/l10n/l10n.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/core/ui/action_tile.dart';
import 'package:coffee_diary/core/ui/progress_dialog.dart';
import 'package:coffee_diary/core/ui/setting_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

void main() {
  group('ActionTile', () {
    testWidgets('shows subtitle, chevron and taps', (tester) async {
      var taps = 0;
      await pumpApp(
        tester,
        Scaffold(
          body: ActionTile(
            icon: Icons.backup_outlined,
            title: 'Data',
            subtitle: 'Never',
            navigates: true,
            onTap: () => taps++,
          ),
        ),
      );
      expect(find.text('Never'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      await tester.tap(find.text('Data'));
      expect(taps, 1);
      expect(
        tester.getSize(find.byType(ListTile)).height,
        greaterThanOrEqualTo(48),
      );
    });

    testWidgets('error paints the subtitle in the error color; null onTap '
        'disables', (tester) async {
      await pumpApp(
        tester,
        const Scaffold(
          body: ActionTile(
            icon: Icons.backup_outlined,
            title: 'Data',
            subtitle: 'Failed',
            error: true,
          ),
        ),
      );
      final scheme = Theme.of(tester.element(find.text('Failed'))).colorScheme;
      expect(
        tester.widget<Text>(find.text('Failed')).style?.color,
        scheme.error,
      );
      expect(tester.widget<ListTile>(find.byType(ListTile)).enabled, isFalse);
      expect(find.byIcon(Icons.chevron_right), findsNothing);
    });
  });

  testWidgets('SettingTile bool row shows its subtitle', (tester) async {
    await pumpApp(
      tester,
      Scaffold(
        body: SettingTile<bool>(
          title: 'Auto',
          subtitle: 'Hint text',
          value: false,
          onChanged: (_) {},
        ),
      ),
    );
    expect(find.text('Hint text'), findsOneWidget);
  });

  group('runWithProgress', () {
    Future<void> pumpHost(
      WidgetTester tester,
      Future<int> Function() task,
      List<Object> out,
    ) => pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              try {
                out.add(
                  await runWithProgress<int>(
                    context,
                    message: 'Working…',
                    task: task,
                  ),
                );
              } on Exception catch (e) {
                out.add(e);
              }
            },
            child: const Text('go'),
          ),
        ),
      ),
    );

    testWidgets('blocks dismissal while running, then closes and returns', (
      tester,
    ) async {
      final done = Completer<int>();
      final out = <Object>[];
      await pumpHost(tester, () => done.future, out);
      await tester.tap(find.text('go'));
      await tester.pump();
      expect(find.text('Working…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tapAt(const Offset(2, 2));
      await tester.pump();
      expect(find.text('Working…'), findsOneWidget);
      done.complete(7);
      await tester.pumpAndSettle();
      expect(find.text('Working…'), findsNothing);
      expect(out, [7]);
    });

    testWidgets('rethrows and still closes', (tester) async {
      final out = <Object>[];
      await pumpHost(tester, () async => throw const FormatException('x'), out);
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      expect(find.text('Working…'), findsNothing);
      expect(out.single, isA<FormatException>());
    });
  });

  for (final locale in const [Locale('en'), Locale('it')]) {
    testWidgets('longest hints fit at 360 dp in $locale, light and dark', (
      tester,
    ) async {
      usePhoneView(tester);
      for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
        await pumpApp(
          tester,
          Builder(
            builder: (context) {
              final l = context.l10n;
              return Scaffold(
                body: ListView(
                  children: [
                    ActionTile(
                      icon: Icons.backup_outlined,
                      title: l.dataExportCsv,
                      subtitle: l.dataExportCsvHint,
                    ),
                    SettingTile<bool>(
                      title: l.backupAuto,
                      subtitle: l.backupAutoHint,
                      value: true,
                      onChanged: (_) {},
                    ),
                    ActionTile(
                      icon: Icons.folder_outlined,
                      title: l.backupLocation,
                      subtitle: l.backupLocationNone,
                      error: true,
                    ),
                  ],
                ),
              );
            },
          ),
          locale: locale,
          settings: AppSettings(themeMode: mode),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(ActionTile), findsNWidgets(2));
      }
    });
  }
}
