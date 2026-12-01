import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/platform/file_transfer.dart';
import '../../../core/ui/snack.dart';

/// The app's page on the developer's website.
const websiteUrl = 'https://speed224.dev/coffee-diary/';

/// The online copy of the privacy statement.
const privacyUrl = 'https://speed224.dev/coffee-diary/privacy/';

/// [url] as shown to people: no scheme, no trailing slash.
String displayUrl(String url) =>
    url.replaceFirst(RegExp('^https://'), '').replaceFirst(RegExp(r'/$'), '');

/// Opens [url] in the system browser; a SnackBar when no app can open it.
Future<void> openWebLink(
  BuildContext context,
  WidgetRef ref,
  String url,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.l10n.linkOpenFailed;
  bool opened;
  try {
    opened = await ref.read(fileTransferProvider).openUrl(url);
  } on PlatformException {
    opened = false;
  }
  if (!opened) snackOn(messenger, failed);
}
