import 'package:material_ui/material_ui.dart';

import '../db/app_database.dart';

/// The icon used for grinders everywhere.
const IconData grinderIcon = Icons.grain_outlined;

/// Sorts [grinders] by lower-cased name.
List<Grinder> sortGrinders(List<Grinder> grinders) =>
    [...grinders]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
