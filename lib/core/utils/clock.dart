import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The current local time; tests override it with a fixed clock (ADR-0025).
///
/// Features that already inject `now` into their repositories keep doing so;
/// this provider is for code that has no other seam (statistics periods).
final nowProvider = Provider<DateTime Function()>((ref) => DateTime.now);
