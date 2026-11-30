import 'dart:io';

import 'package:coffee_diary/core/ui/photo_field.dart';
import 'package:coffee_diary/core/ui/photo_thumb.dart';
import 'package:coffee_diary/core/ui/photo_viewer_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_app.dart';

/// Lets the image loader fail for a missing file (real I/O).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  final missing = File('/definitely/not/here.jpg');

  testWidgets('PhotoField empty shows the add label and is tappable', (
    tester,
  ) async {
    var taps = 0;
    await pumpApp(
      tester,
      Scaffold(
        body: PhotoField(
          file: null,
          addLabel: 'Add a photo',
          semanticLabel: 'Coffee photo',
          onTap: () => taps++,
        ),
      ),
    );
    expect(find.text('Add a photo'), findsOneWidget);
    final size = tester.getSize(find.byType(PhotoField));
    expect(size.height, lessThanOrEqualTo(PhotoField.maxHeight));
    await tester.tap(find.text('Add a photo'));
    expect(taps, 1);
  });

  testWidgets('PhotoField with a missing file falls back to the empty look', (
    tester,
  ) async {
    await pumpApp(
      tester,
      Scaffold(
        body: PhotoField(
          file: missing,
          addLabel: 'Add a photo',
          semanticLabel: 'Coffee photo',
          onTap: () {},
        ),
      ),
    );
    await _settle(tester);
    expect(find.text('Add a photo'), findsOneWidget);
  });

  testWidgets('PhotoThumb is a 48 dp target even when small', (tester) async {
    var taps = 0;
    await pumpApp(
      tester,
      Scaffold(
        body: Center(
          child: PhotoThumb(
            file: missing,
            size: 40,
            semanticLabel: 'Side 1',
            onTap: () => taps++,
          ),
        ),
      ),
    );
    await _settle(tester);
    expect(
      tester.getSize(find.byType(InkWell)).shortestSide,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(find.byType(InkWell));
    expect(taps, 1);
    expect(find.byIcon(Icons.image_not_supported_outlined), findsOneWidget);
  });

  testWidgets('PhotoViewerPage closes with its button', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PhotoViewerPage(file: missing),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(PhotoViewerPage), findsNothing);
  });
}
