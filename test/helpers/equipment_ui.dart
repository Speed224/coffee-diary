import 'dart:async';

import 'package:coffee_diary/core/ui/picker_field.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// Shared finders and actions for the equipment, grinder, recipe and
/// catalog-value flow tests (real app, English or Italian).

/// Taps [finder] and settles.
Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Taps the text [text].
Future<void> tapText(WidgetTester tester, String text) =>
    tapAndSettle(tester, find.text(text));

/// Taps the app bar back button (`pageBack` only knows the English tooltip).
Future<void> goBack(WidgetTester tester) =>
    tapAndSettle(tester, find.byType(BackButton));

/// The text form field labelled [label].
Finder fieldOf(String label) => find.widgetWithText(TextFormField, label);

/// Taps the [PickerField] labelled [label].
Future<void> tapPicker(WidgetTester tester, String label) =>
    tapAndSettle(tester, find.widgetWithText(PickerField, label));

/// Types [text] into the field [label] and pumps so dirty tracking runs.
Future<void> typeInto(WidgetTester tester, String label, String text) async {
  await tester.enterText(fieldOf(label), text);
  await tester.pump();
}

/// Taps the Save button (English or Italian [label]).
Future<void> tapSave(WidgetTester tester, {String label = 'Save'}) =>
    tapAndSettle(tester, find.widgetWithText(FilledButton, label));

/// Whether the Save button is enabled.
bool saveEnabled(WidgetTester tester, {String label = 'Save'}) => tester
    .widget<FilledButton>(find.widgetWithText(FilledButton, label))
    .enabled;

/// Opens the row menu of the list row titled [title] and taps [action].
Future<void> rowAction(WidgetTester tester, String title, String action) async {
  await tapAndSettle(
    tester,
    find.descendant(
      of: find.widgetWithText(ListTile, title),
      matching: find.byIcon(Icons.more_vert),
    ),
  );
  await tapText(tester, action);
}

/// Opens the app bar menu (the three dots) and taps [action].
Future<void> appBarAction(WidgetTester tester, String action) async {
  await tapAndSettle(
    tester,
    find.descendant(
      of: find.byType(AppBar),
      matching: find.byIcon(Icons.more_vert),
    ),
  );
  await tapText(tester, action);
}

/// Pushes [route] on the real app's router and settles.
Future<void> goTo(WidgetTester tester, String route) async {
  final context = tester.element(
    find.byType(NavigationBar, skipOffstage: false),
  );
  unawaited(GoRouter.of(context).push(route));
  await tester.pumpAndSettle();
}
