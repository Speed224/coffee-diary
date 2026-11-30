import 'dart:async';

import 'package:coffee_diary/core/ui/form_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

/// Hosts a [FormPage] whose bottom area is one custom button; the last `save`
/// the page handed over is kept in [last].
class _Probe {
  VoidCallback? last;

  Widget Function(BuildContext, VoidCallback?) get actions =>
      (context, save) => Material(
        child: TextButton(
          key: const Key('custom'),
          onPressed: last = save,
          child: const Text('Custom'),
        ),
      );
}

Widget _page(
  _Probe probe, {
  required Future<void> Function() onSave,
  String? Function(String?)? validator,
}) => FormPage(
  title: 'Brew',
  onSave: onSave,
  actions: probe.actions,
  children: [
    TextFormField(
      decoration: const InputDecoration(labelText: 'Dose'),
      validator: validator,
    ),
  ],
);

void main() {
  testWidgets('actions replaces the default Save button', (tester) async {
    await pumpApp(tester, _page(_Probe(), onSave: () async {}));
    expect(find.text('Custom'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Save'), findsNothing);
    expect(find.text('Save'), findsNothing);
  });

  testWidgets('save runs onSave once the form is valid', (tester) async {
    var saved = 0;
    await pumpApp(tester, _page(_Probe(), onSave: () async => saved++));
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(saved, 1);
  });

  testWidgets('save validates first and blocks on an error', (tester) async {
    var saved = 0;
    await pumpApp(
      tester,
      _page(
        _Probe(),
        onSave: () async => saved++,
        validator: (v) => (v ?? '').isEmpty ? 'Dose needed' : null,
      ),
    );
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(saved, 0);
    expect(find.text('Dose needed'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '18');
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(saved, 1);
  });

  testWidgets('save is null while saving, then comes back', (tester) async {
    final probe = _Probe();
    final gate = Completer<void>();
    await pumpApp(tester, _page(probe, onSave: () => gate.future));
    expect(probe.last, isNotNull);
    await tester.tap(find.text('Custom'));
    await tester.pump();
    expect(probe.last, isNull);
    gate.complete();
    await tester.pumpAndSettle();
    expect(probe.last, isNotNull);
  });

  testWidgets('an Exception resets saving and shows the error snackbar', (
    tester,
  ) async {
    final probe = _Probe();
    var calls = 0;
    await pumpApp(
      tester,
      _page(
        probe,
        onSave: () async {
          calls++;
          throw Exception('boom');
        },
      ),
    );
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t save. Try again.'), findsOneWidget);
    expect(
      find.text('Couldn’t save. Try again.').hitTestable(),
      findsOneWidget,
    );
    expect(probe.last, isNotNull);
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a custom area does not break the Italian error text', (
    tester,
  ) async {
    await pumpApp(
      tester,
      _page(_Probe(), onSave: () async => throw Exception('boom')),
      locale: const Locale('it'),
    );
    await tester.tap(find.text('Custom'));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
  });
}
