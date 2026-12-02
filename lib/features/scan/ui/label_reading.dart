import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/photos/photo_flow.dart';

/// The reading life cycle of a label review (coffee or water): the sides,
/// the loading state and the latest result.
class LabelReading<T> extends ChangeNotifier {
  /// Reads [images] (front first) with `parse`; call [read] to start.
  LabelReading({required List<String> images, required this._parse})
    : _images = [...images];

  /// Most sides a label can have.
  static const maxSides = 3;

  final List<String> _images;
  final Future<T> Function(List<String>) _parse;
  final List<File> _sides = [];
  int _generation = 0;
  bool _disposed = false;

  /// The photos, front first.
  List<String> get images => List.unmodifiable(_images);

  /// True while a read runs.
  bool get loading => _loading;
  bool _loading = true;

  /// The latest result; null after a failure (or before the first read).
  T? get result => _result;
  T? _result;

  /// Whether another side can be photographed now.
  bool get canAddSide => _images.length < maxSides && !_loading;

  /// Reads every side again. A stale read never overwrites a newer one; any
  /// `Exception` (OCR, parser) leaves [result] null (the failed state).
  Future<void> read() async {
    final generation = ++_generation;
    if (!_loading) {
      _loading = true;
      notifyListeners();
    }
    T? result;
    try {
      result = await _parse(List.of(_images));
    } on Exception {
      result = null;
    }
    if (_disposed || generation != _generation) return;
    _result = result;
    _loading = false;
    notifyListeners();
  }

  /// Takes one more side (camera or gallery, not kept) and reads again.
  Future<void> addSide(BuildContext context, WidgetRef ref) async {
    final taken = await takePhoto(context, ref, keep: false);
    if (taken == null) return;
    if (_disposed) {
      await deleteCapture(taken.original);
      return;
    }
    _sides.add(taken.original);
    _images.add(taken.original.path);
    await read();
  }

  /// Deletes the sides this reading added.
  @override
  void dispose() {
    _disposed = true;
    for (final side in _sides) {
      unawaited(deleteCapture(side));
    }
    super.dispose();
  }
}
