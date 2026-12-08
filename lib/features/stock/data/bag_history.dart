import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/brew/brew_providers.dart';
import '../../../core/brew/brews_repository.dart';
import '../../../core/db/app_database.dart';
import '../../../core/stock/stock_providers.dart';

/// One line of a bag's history (R17): a brew or a removal, never both.
class BagHistoryEntry {
  /// A brew that used the bag; [grams] is what its part took from it.
  BagHistoryEntry.brew(BrewEntry this.brewEntry, {required this.grams})
    : withdrawal = null,
      at = brewEntry.brew.brewedAt,
      createdAt = brewEntry.brew.createdAt;

  /// Grams removed from the bag without a brew.
  BagHistoryEntry.removal(LotWithdrawal this.withdrawal)
    : brewEntry = null,
      at = withdrawal.removedAt,
      createdAt = withdrawal.createdAt,
      grams = withdrawal.grams;

  /// The brew, for a brew line.
  final BrewEntry? brewEntry;

  /// The removal, for a removal line.
  final LotWithdrawal? withdrawal;

  /// When it happened (UTC): `brewedAt` or `removedAt`.
  final DateTime at;

  /// Tie-break when two lines share [at].
  final DateTime createdAt;

  /// Grams that left the bag: the brew part's grams or the removed grams.
  final double grams;
}

/// The brews of bag [lotId] taken from [diary] and its [removals], newest
/// first (`at`, then `createdAt`, both descending). Pure.
List<BagHistoryEntry> bagHistory(
  String lotId,
  List<BrewEntry> diary,
  List<LotWithdrawal> removals,
) {
  final entries = [
    for (final e in diary)
      for (final part in e.parts)
        if (part.lot.id == lotId) BagHistoryEntry.brew(e, grams: part.grams),
    for (final r in removals) BagHistoryEntry.removal(r),
  ];
  entries.sort((a, b) {
    final byAt = b.at.compareTo(a.at);
    return byAt != 0 ? byAt : b.createdAt.compareTo(a.createdAt);
  });
  return entries;
}

/// The history of one bag, from the diary (no extra brew query) and its
/// removals.
final bagHistoryProvider = Provider.autoDispose
    .family<AsyncValue<List<BagHistoryEntry>>, String>((ref, lotId) {
      final diary = ref.watch(diaryProvider);
      final removals = ref.watch(lotWithdrawalsProvider(lotId));
      final error = diary.error ?? removals.error;
      if (error != null) {
        return AsyncError(error, diary.stackTrace ?? removals.stackTrace!);
      }
      if (!diary.hasValue || !removals.hasValue) return const AsyncLoading();
      return AsyncData(bagHistory(lotId, diary.value!, removals.value!));
    });
