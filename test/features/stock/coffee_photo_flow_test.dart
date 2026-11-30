import 'dart:io';

import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/photos/photo_providers.dart';
import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/data_ui.dart';
import '../../helpers/fake_photo_capture.dart';
import '../../helpers/fake_text_recognizer.dart';
import '../../helpers/photo_files.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/temp_dir.dart';

OcrLine _line(String text, double top) =>
    OcrLine(text: text, left: 0.1, top: top, width: 0.5, height: 0.03);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Picks "Choose from gallery" and waits for the photo to be stored (the
/// progress spinner never settles).
Future<void> _pickGallery(WidgetTester tester) async {
  await tester.tap(find.text('Choose from gallery'));
  await tester.pump();
  await untilIdle(tester);
}

void main() {
  late FakePhotoCapture capture;
  late FakeTextRecognizer ocr;
  late File original;

  setUp(() {
    capture = FakePhotoCapture();
    ocr = FakeTextRecognizer();
    original = File('${createTestDir().path}/shot.jpg')
      ..writeAsBytesSync(jpegBytes());
    ocr.pages[original.path] = OcrPage([
      _line('Hazel Roasters', 0.05),
      _line('Origin: Kenya', 0.3),
      _line('Process: Washed', 0.4),
    ]);
  });

  Future<AppDatabase> open(WidgetTester tester) async {
    usePhoneView(tester);
    final db = await pumpCoffeeDiary(
      tester,
      overrides: [
        photoCaptureProvider.overrideWithValue(capture),
        textRecognizerProvider.overrideWithValue(ocr),
      ],
    );
    await tapNavDestination(tester, 'Stock');
    return db;
  }

  testWidgets('Stock camera button: gallery, review, fill, save', (
    tester,
  ) async {
    capture.script.add(original);
    final db = await open(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    final store = container.read(photoStoreProvider);

    await _tap(tester, find.byTooltip('Add coffee from photo'));
    await _pickGallery(tester);

    expect(find.text('Check the label'), findsOneWidget);
    expect(find.text('Kenya'), findsOneWidget);
    await _tap(tester, find.text('Fill the form'));

    expect(
      find.widgetWithText(TextFormField, 'Hazel Roasters'),
      findsOneWidget,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name'),
      'Gatomba',
    );
    await _tap(tester, find.text('Save'));
    await untilIdle(tester);

    final coffee = await tester.runAsync(
      () => db.select(db.coffees).getSingle(),
    );
    expect(coffee!.photoPath, isNotNull);
    expect(await tester.runAsync(() => store.exists(coffee.photoPath)), isTrue);
  });

  testWidgets('cancelled capture from Stock stays on Stock, no file', (
    tester,
  ) async {
    await open(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    final store = container.read(photoStoreProvider);
    await _tap(tester, find.byTooltip('Add coffee from photo'));
    await _tap(tester, find.text('Choose from gallery'));

    expect(capture.sources, [PhotoSource.gallery]);
    expect(find.text('New coffee'), findsNothing);
    expect(photoFileNames(store), isEmpty);
  });

  testWidgets('discarding a new coffee leaves no photo file', (tester) async {
    capture.script.add(original);
    await open(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    final store = container.read(photoStoreProvider);
    await _tap(tester, find.byTooltip('Add coffee from photo'));
    await _pickGallery(tester);
    await _tap(tester, find.byIcon(Icons.close));
    expect(find.byType(Image), findsWidgets);

    await _tap(tester, find.byType(BackButton));
    await _tap(tester, find.text('Discard'));
    await untilIdle(tester);
    expect(photoFileNames(store), isEmpty);
  });

  testWidgets('camera denied opens a dialog with Open Settings', (
    tester,
  ) async {
    capture.script.add(const PhotoException(PhotoProblem.cameraDenied));
    await open(tester);
    await _tap(tester, find.byTooltip('Add coffee from photo'));
    await _tap(tester, find.text('Take a photo'));
    expect(find.text('Camera access is off'), findsOneWidget);
    await _tap(tester, find.text('Open Settings'));
    expect(capture.settingsOpened, 1);
  });

  testWidgets('unreadable text shows the failed state', (tester) async {
    capture.script.add(original);
    ocr.error = const OcrException('failed');
    await open(tester);
    await _tap(tester, find.byTooltip('Add coffee from photo'));
    await _pickGallery(tester);
    expect(find.text('Can’t read this photo'), findsOneWidget);
    await _tap(tester, find.text('Continue'));
    expect(find.text('New coffee'), findsOneWidget);
  });
}
