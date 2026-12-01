import 'package:coffee_diary/core/platform/google_auth.dart';

/// A [GoogleAuth] with scripted tokens and failures that records calls.
class FakeGoogleAuth implements GoogleAuth {
  /// What [isAvailable] returns.
  bool available = true;

  /// Tokens handed out in order; `tok` once empty.
  final List<String> tokens = [];

  /// The account each grant reports (null: Play services did not say).
  String? account;

  /// Set to make [driveToken] throw this failure.
  GoogleAuthFailure? failure;

  /// Set to make the interactive [driveToken] return null (user cancelled).
  bool cancel = false;

  /// `interactive:account` for each [driveToken] call.
  final List<String> requests = [];

  /// Tokens passed to [clearToken].
  final List<String> cleared = [];

  /// Accounts passed to [revoke].
  final List<String> revoked = [];

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<DriveGrant?> driveToken({
    required bool interactive,
    String? account,
  }) async {
    requests.add('$interactive:$account');
    if (failure case final f?) throw GoogleAuthException(f);
    if (interactive && cancel) return null;
    return DriveGrant(
      tokens.isEmpty ? 'tok' : tokens.removeAt(0),
      account: this.account,
    );
  }

  @override
  Future<void> clearToken(String token) async => cleared.add(token);

  @override
  Future<void> revoke(String account) async => revoked.add(account);
}
