import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The current local time; tests override it with a fixed clock (ADR-0025).
///
/// Features that already inject `now` into their repositories keep doing so;
/// this provider is for code that has no other seam (statistics periods).
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The time of the last "the day may have changed" tick: refreshes when the
/// app resumes and at the next local midnight, so state derived from "now"
/// (a due maintenance item) never goes stale. Watch it to recompute.
final dayTickProvider = Provider.autoDispose<DateTime>((ref) {
  final now = ref.watch(nowProvider)();
  final midnight = DateTime(now.year, now.month, now.day + 1);
  final timer = Timer(midnight.difference(now), ref.invalidateSelf);
  final lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(() {
    timer.cancel();
    lifecycle.dispose();
  });
  return now;
});
