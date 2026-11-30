import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Remembers the last data of an [AsyncValue] so a card keeps showing the
/// previous period while the new range loads: the list keeps its height and
/// scroll offset instead of collapsing for a frame. Hold one per watched
/// provider in a `State`.
class KeepLast<T> {
  T? _last;

  /// The current data of [async], else the last data seen (null at first load).
  T? call(AsyncValue<T> async) {
    final value = async.value;
    if (value != null) _last = value;
    return _last;
  }
}
