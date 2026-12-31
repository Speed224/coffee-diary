import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app/launch.dart';
import 'app/licenses.dart';
import 'core/recovery/diary_recovery.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerExtraLicenses();
  await launch(
    DiaryRecovery(
      documents: await getApplicationDocumentsDirectory(),
      support: await getApplicationSupportDirectory(),
    ),
    Directory('${(await getTemporaryDirectory()).path}/captures'),
  );
}
