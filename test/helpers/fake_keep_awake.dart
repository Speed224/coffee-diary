import 'package:coffee_diary/core/platform/keep_awake.dart';

/// A [KeepAwake] that records the calls instead of using the channel.
class FakeKeepAwake extends KeepAwake {
  /// Creates an empty recorder.
  FakeKeepAwake();

  /// Every value passed to [set], in order.
  final List<bool> calls = [];

  /// Whether the last call turned the wake lock on.
  bool get isOn => calls.isNotEmpty && calls.last;

  @override
  Future<void> set(bool on) async => calls.add(on);
}
