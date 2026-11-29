import 'package:material_ui/material_ui.dart';

/// Shows a modal radio list; returns `(value: picked)`, or null if dismissed.
///
/// The record wrapper lets callers tell a dismissal from picking a null option.
Future<({T value})?> showChoiceSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required T selected,
  required String Function(T) labelOf,
}) {
  final items = [...options];
  if (!items.contains(selected)) {
    var at = items.length;
    if (selected is Comparable) {
      for (var i = 0; i < items.length; i++) {
        final o = items[i];
        if (o is Comparable && o.compareTo(selected) > 0) {
          at = i;
          break;
        }
      }
    }
    items.insert(at, selected);
  }
  return showModalBottomSheet<({T value})>(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              title: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            RadioGroup<T>(
              groupValue: selected,
              onChanged: (v) => Navigator.of(context).pop((value: v as T)),
              child: Column(
                children: [
                  for (final o in items)
                    RadioListTile<T>(value: o, title: Text(labelOf(o))),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
