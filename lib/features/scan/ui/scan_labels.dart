import '../../../core/catalog/catalog_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../data/scan_models.dart';

/// Caption of a review row: the catalog title or the form's own field label.
String scanFieldLabel(AppLocalizations l10n, ScanField field) {
  final kind = field.kind;
  if (kind != null) return catalogKindTitle(l10n, kind);
  return switch (field) {
    ScanField.roaster => l10n.fieldRoaster,
    ScanField.name => l10n.fieldName,
    ScanField.region => l10n.fieldRegion,
    ScanField.farm => l10n.fieldFarm,
    _ => field.name,
  };
}
