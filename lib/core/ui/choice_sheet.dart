import 'package:material_ui/material_ui.dart';

/// Shows a modal radio list and returns the tapped option (null if dismissed).
Future<T?> showChoiceSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required T selected,
  required String Function(T) labelOf,
}) {
  final items = [...options];
  if (!items.contains(selected)) {
    items.add(selected);
    if (selected is Comparable) {
      items.sort((a, b) => (a as Comparable).compareTo(b));
    }
  }
  return showModalBottomSheet<T>(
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
              onChanged: (v) => Navigator.of(context).pop(v),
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
