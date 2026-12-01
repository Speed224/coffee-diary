import 'dart:async';
import 'dart:io';

import 'package:coffee_diary/app/router.dart';
import 'package:coffee_diary/core/db/app_database.dart';
import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:coffee_diary/core/settings/app_settings.dart';
import 'package:coffee_diary/features/scan/data/scan_models.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'data_ui.dart';
import 'fake_photo_capture.dart';
import 'fake_text_recognizer.dart';
import 'photo_files.dart';
import 'pump_app.dart';
import 'scan_kit.dart';
import 'temp_dir.dart';

/// A recognizer that waits for [open] before it answers (the "reading" state).
class GatedRecognizer extends FakeTextRecognizer {
  /// Completed by the test to let [recognize] answer.
  final Completer<void> gate = Completer<void>();

  @override
  Future<OcrPage> recognize(
    String path, {
    int maxEdge = PhotoSpec.ocrMaxEdge,
  }) async {
    await gate.future;
    return super.recognize(path, maxEdge: maxEdge);
  }
}

/// Pushes the review screen of the real app and records what it returns.
class ReviewRig {
  /// Creates a rig over [ocr] (a [FakeTextRecognizer] by default).
  ReviewRig(this.tester, {FakeTextRecognizer? ocr})
    : ocr = ocr ?? FakeTextRecognizer();

  /// The test driver.
  final WidgetTester tester;

  /// The scripted recognizer.
  final FakeTextRecognizer ocr;

  /// The scripted camera (used by "Add another side").
  final FakePhotoCapture capture = FakePhotoCapture();

  /// Whether the review has been popped.
  bool closed = false;

  /// What the review popped (null = skipped or still open).
  ScanOutcome? outcome;

  /// The popped prefill, if the review filled the form.
  CoffeePrefill? get result => switch (outcome) {
    final CoffeePrefill p => p,
    _ => null,
  };

  /// The in-memory database.
  late AppDatabase db;

  final Directory _dir = createTestDir();

  /// A JPEG file that reads as [page] (a fixture name or an [OcrPage]).
  File image(Object page, [String? name]) {
    final file = File('${_dir.path}/${name ?? 'side${ocr.pages.length}'}.jpg')
      ..writeAsBytesSync(jpegBytes(ocr.pages.length));
    ocr.pages[file.path] = page is OcrPage ? page : loadOcr(page as String)[0];
    return file;
  }

  /// One file per page of the fixture [name] (front first).
  List<File> sides(String name) => [
    for (final page in loadOcr(name)) image(page),
  ];

  /// Opens the review for [images] (their pages are in [ocr]).
  ///
  /// Returns while it may still be reading: call [untilRead] to wait.
  Future<void> open(
    List<File> images, {
    Set<ScanField> filled = const {},
    bool newCoffee = false,
    AppSettings settings = const AppSettings(),
    bool phone = false,
    List<Override> overrides = const [],
  }) async {
    if (phone) {
      usePhoneView(tester);
    } else {
      useTallView(tester);
    }
    db = await pumpCoffeeDiary(
      tester,
      settings: settings,
      overrides: [
        photoCaptureProvider.overrideWithValue(capture),
        textRecognizerProvider.overrideWithValue(ocr),
        ...overrides,
      ],
    );
    final context = tester.element(find.byType(Scaffold).first);
    unawaited(
      GoRouter.of(context)
          .push<ScanOutcome>(
            AppRoutes.scan,
            extra: ScanRequest(
              images: [for (final f in images) f.path],
              filled: filled,
              newCoffee: newCoffee,
            ),
          )
          .then((value) {
            closed = true;
            outcome = value;
          }),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Waits (real time) until the spinner is gone.
  Future<void> untilRead() async {
    await untilTrue(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
  }
}

/// The chip (filter or choice) showing [label]; [at] picks among duplicates.
Finder chipOf(String label, {int at = 0}) => find
    .ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate(
        (w) => w is FilterChip || w is ChoiceChip,
      ),
    )
    .at(at);

/// Whether the chip showing [label] is on.
bool chipOn(WidgetTester tester, String label, {int at = 0}) {
  final w = tester.widget(chipOf(label, at: at));
  return w is FilterChip ? w.selected : (w as ChoiceChip).selected;
}

/// Taps the chip showing [label] and settles.
Future<void> tapChip(WidgetTester tester, String label, {int at = 0}) async {
  await tester.tap(chipOf(label, at: at));
  await tester.pumpAndSettle();
}
