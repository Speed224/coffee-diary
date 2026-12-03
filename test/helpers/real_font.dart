import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the real Roboto of the Flutter SDK (the tests' default font is about
/// one em wide per glyph) so layout checks match a phone. Throws a
/// [StateError] listing the places it looked when the SDK fonts are missing
/// (the flutter tool sets FLUTTER_ROOT).
Future<void> loadRoboto() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final root = Platform.environment['FLUTTER_ROOT'];
  final dirs = [
    ?root,
    '/opt/homebrew/share/flutter',
    '${Platform.environment['HOME']}/flutter',
  ];
  for (final d in dirs) {
    final dir = '$d/bin/cache/artifacts/material_fonts';
    final files = [
      'Regular',
      'Medium',
      'Bold',
    ].map((w) => File('$dir/Roboto-$w.ttf')).toList();
    if (!files.every((f) => f.existsSync())) continue;
    final loader = FontLoader('Roboto');
    for (final f in files) {
      loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
    }
    await loader.load();
    return;
  }
  throw StateError(
    'SDK Roboto not found; the 360x640 layout checks need it. Looked in: '
    '${dirs.join(', ')}',
  );
}
