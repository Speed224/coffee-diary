/// A Drive backup location ref: `gdrive:<email>?folder=<id>[&file=<id>]`.
class DriveRef {
  /// Creates a ref.
  const DriveRef({required this.account, required this.folderId, this.fileId});

  /// The ref in [ref]; null when it is not a `gdrive:` ref.
  static DriveRef? parse(String ref) {
    final uri = Uri.tryParse(ref);
    final folder = uri?.queryParameters['folder'];
    if (uri == null || uri.scheme != 'gdrive' || folder == null) return null;
    if (uri.path.isEmpty) return null;
    return DriveRef(
      account: Uri.decodeComponent(uri.path),
      folderId: folder,
      fileId: uri.queryParameters['file'],
    );
  }

  /// The Google account (email).
  final String account;

  /// The app's "Coffee Diary" folder.
  final String folderId;

  /// The backup file; null until the first upload.
  final String? fileId;

  /// Whether refs [a] and [b] are both Drive refs of the same account
  /// (re-picking it must not revoke the grant just given).
  static bool sameAccount(String a, String b) {
    final account = parse(a)?.account;
    return account != null && account == parse(b)?.account;
  }

  /// The string form.
  String get ref => Uri(
    scheme: 'gdrive',
    path: account,
    queryParameters: {'folder': folderId, 'file': ?fileId},
  ).toString();
}
