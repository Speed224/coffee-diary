import 'package:drift/drift.dart';

/// A user-ordered, archivable row with a name: grinders, waters (ADR-0039).
abstract class OrderedItem extends DataClass {
  /// Lets the generated drift row classes extend it.
  const OrderedItem();

  /// Primary key (UUID).
  String get id;

  /// Display name.
  String get name;

  /// Free notes.
  String? get notes;

  /// Position in the user's order (ADR-0038).
  int get sortOrder;

  /// Hidden from pickers when true.
  bool get archived;
}

/// The writes the shared list page needs (ADR-0038 order, archive, delete).
abstract interface class OrderedItemsRepository<T extends OrderedItem> {
  /// Puts [ids] first, in this order; the other rows follow in their order.
  Future<void> reorder(List<String> ids);

  /// Archives or restores row [id].
  Future<void> setArchived(String id, bool archived);

  /// Deletes row [id]; throws `InUseException` when it is referenced.
  Future<void> delete(String id);
}
