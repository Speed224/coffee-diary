// Spec M7 §8: the photo pipeline on a real device.
//
// - normalize: upright, long edge <= 1600 px, no GPS/Make/Model/DateTime;
// - OCR: the platform engine returns lines for a printed label;
// - export: a coffee with a photo -> the ZIP holds `photos/<uuid>.jpg`.
//
// The first two need the native channels (Android/iOS). Anywhere else (CI on
// `flutter-tester`) they are skipped and the export test still runs.
// Images: test/fixtures/photos, made by tool/make_photo_fixtures.swift.
import 'dart:convert' show latin1;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:coffee_diary/core/export/zip.dart';
import 'package:coffee_diary/core/platform/photo_capture.dart';
import 'package:coffee_diary/core/platform/text_recognizer.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter/services.dart' show MissingPluginException;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import '../test/fixtures/photos/photo_fixture_bytes.dart';
import '../test/helpers/jpeg_exif.dart';
import '../test/helpers/photo_files.dart';
import '../test/helpers/temp_dir.dart';
import '../test/helpers/test_db.dart';
import '../test/helpers/transfer.dart';

/// Native channels exist only in the app on a phone.
final Object? noNative = (Platform.isAndroid || Platform.isIOS)
    ? null
    : 'needs the native photo/OCR channels (Android or iOS device)';

/// Decoded size and RGBA pixels of [bytes].
Future<(int, int, ByteData)> decode(List<int> bytes) async {
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData())!;
  return (image.width, image.height, data);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  test('the fixture is what the test needs', () {
    final exif = JpegExif.parse(exifRotatedJpeg);
    expect(exif.orientation, 6);
    expect(
      [exif.hasGps, exif.hasMake, exif.hasModel, exif.hasDateTime],
      [true, true, true, true],
    );
  });

  test('normalize: upright, <= 1600 px, no GPS/Make/Model/DateTime', () async {
    final dir = createTestDir();
    final src = File('${dir.path}/in.jpg')..writeAsBytesSync(exifRotatedJpeg);
    final dest = File('${dir.path}/out.jpg');
    try {
      await const ChannelPhotoCapture().normalize(src, dest);
    } on MissingPluginException {
      markTestSkipped('photo channel missing');
      return;
    }
    final out = dest.readAsBytesSync();
    final exif = JpegExif.parse(out);
    expect(exif.hasGps, isFalse, reason: 'GPS must be stripped');
    expect(exif.hasMake, isFalse);
    expect(exif.hasModel, isFalse);
    expect(exif.hasDateTime, isFalse);
    expect(exif.orientation ?? 1, 1, reason: 'pixels are already rotated');
    expect(latin1.decode(out), isNot(contains('FakeMaker')));

    // Stored 2400x1200 + orientation 6 displays as portrait 1200x2400.
    final (w, h, px) = await decode(out);
    expect(h, greaterThan(w), reason: 'upright (portrait)');
    expect(h > w ? h : w, lessThanOrEqualTo(PhotoSpec.storedMaxEdge));
    expect(h, closeTo(PhotoSpec.storedMaxEdge, 2));
    // The red square was at the stored top-left: displayed top-right.
    int red(int x, int y) =>
        px.getUint8((y * w + x) * 4) - px.getUint8((y * w + x) * 4 + 1);
    expect(red(w - 20, 20), greaterThan(150), reason: 'top-right is red');
    expect(red(20, 20), lessThan(50), reason: 'top-left is white');
    expect(red(w - 20, h - 20), lessThan(50), reason: 'bottom-right white');
  }, skip: noNative);

  test('OCR returns the printed lines of a label', () async {
    final dir = createTestDir();
    final src = File('${dir.path}/label.jpg')..writeAsBytesSync(labelJpeg);
    const recognizer = ChannelTextRecognizer();
    addTearDown(recognizer.release);
    final OcrPage page;
    try {
      page = await recognizer.recognize(src.path);
    } on MissingPluginException {
      markTestSkipped('ocr channel missing');
      return;
    }
    expect(page.lines, isNotEmpty);
    final text = page.lines.map((l) => l.text.toLowerCase()).join('\n');
    expect(text, contains('gatomba'));
    expect(text, contains('yirgacheffe'));
  }, skip: noNative);

  test('a coffee with a photo exports photos/<uuid>.jpg in the ZIP', () async {
    final t = TestTransfer(createTestDb());
    const name = 'photos/0a1b2c3d-0000-4000-8000-000000000001.jpg';
    writePhoto(t.photos, name, exifRotatedJpeg);
    await insertCoffee(t.db, 'c1', photoPath: name);

    final zip = await t.transfer.buildBackup(dir: t.temp);
    final reader = await ZipReader.open(zip);
    addTearDown(reader.close);
    expect(reader.entries.map((e) => e.name), ['data.json', name]);
    final entry = reader.entries.last;
    expect(
      await reader.read(entry, maxBytes: 1 << 22),
      exifRotatedJpeg.toList(),
    );
  });
}
