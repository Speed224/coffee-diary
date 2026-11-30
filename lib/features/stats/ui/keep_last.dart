import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Remembers the last data of an [AsyncValue] so a card keeps showing the
/// previous period while the new range loads: the list keeps its height and
/// scroll offset instead of collapsing for a frame. Hold one per watched
/// provider in a `State`.
///
/// The data is paired with the key it was loaded for ([key], e.g. the
/// `StatsRange`), so a widget that indexes the data by that key (bucket
/// edges) uses [key], not the current one, while the data is stale.
class KeepLast<T, K> {
  T? _last;
  K? _key;

  /// The key the data returned by the last call was loaded for.
  K? get key => _key;

  /// The data of [async] (loaded for [forKey]), else the last data seen
  /// (null at first load).
  T? call(AsyncValue<T> async, K forKey) {
    final value = async.value;
    if (value != null) {
      _last = value;
      _key = forKey;
    }
    return _last;
  }
}
