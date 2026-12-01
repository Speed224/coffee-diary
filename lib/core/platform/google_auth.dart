import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Why no Drive token was returned.
enum GoogleAuthFailure {
  /// No network.
  offline,

  /// Account choice or consent is needed, but the call could not show UI.
  needsUser,

  /// No Android OAuth client matches this package and signing key.
  notSetUp,

  /// No Google Play services (or no native side: iOS, tests).
  unavailable,

  /// Anything else.
  failed,
}

/// A Drive authorization did not give a token.
class GoogleAuthException implements Exception {
  /// Creates the exception.
  const GoogleAuthException(this.failure);

  /// Why.
  final GoogleAuthFailure failure;

  @override
  String toString() => 'GoogleAuthException(${failure.name})';
}

/// A `drive.file` access token and the account Play services authorized.
class DriveGrant {
  /// Creates a grant.
  const DriveGrant(this.token, {this.account});

  /// The short-lived access token (never stored).
  final String token;

  /// The authorized account's email; null when Play services did not say.
  final String? account;
}

/// `drive.file` authorization through Google Play services (ADR-0037).
/// No token is stored by the app: Play services caches the grant.
abstract interface class GoogleAuth {
  /// Google Play services present (Android). False on iOS (missing plugin).
  Future<bool> isAvailable();

  /// A `drive.file` grant for [account] (email; null = let the user
  /// choose). [interactive]: may show account choice/consent; returns null
  /// when the user cancels. Non-interactive never shows UI: it throws
  /// `needsUser` instead.
  Future<DriveGrant?> driveToken({required bool interactive, String? account});

  /// Drops a token the API rejected (401) from Play services' cache.
  Future<void> clearToken(String token);

  /// Revokes this app's access for [account]. Best effort.
  Future<void> revoke(String account);
}

/// The [GoogleAuth] on the `coffee_diary/google_auth` platform channel.
class ChannelGoogleAuth implements GoogleAuth {
  /// Creates the auth; [channel] is injectable for tests.
  const ChannelGoogleAuth({this.channel = defaultChannel});

  /// The channel the native side listens on.
  static const MethodChannel defaultChannel = MethodChannel(
    'coffee_diary/google_auth',
  );

  /// The channel used.
  final MethodChannel channel;

  Future<T?> _invoke<T>(String method, [Map<String, Object?>? args]) async {
    try {
      return await channel.invokeMethod<T>(method, args);
    } on PlatformException catch (e) {
      throw GoogleAuthException(
        GoogleAuthFailure.values
                .where((f) => f.name == e.code && f != GoogleAuthFailure.failed)
                .firstOrNull ??
            GoogleAuthFailure.failed,
      );
    } on MissingPluginException {
      throw const GoogleAuthException(GoogleAuthFailure.unavailable);
    }
  }

  @override
  Future<bool> isAvailable() async {
    try {
      return await _invoke<bool>('isAvailable') ?? false;
    } on GoogleAuthException {
      return false;
    }
  }

  @override
  Future<DriveGrant?> driveToken({
    required bool interactive,
    String? account,
  }) async {
    final map = await _invoke<Map<Object?, Object?>>('driveToken', {
      'interactive': interactive,
      'account': account,
    });
    if (map == null) return null;
    final token = map['token'];
    final authorized = map['account'];
    if (token is! String) {
      throw const GoogleAuthException(GoogleAuthFailure.failed);
    }
    return DriveGrant(token, account: authorized is String ? authorized : null);
  }

  @override
  Future<void> clearToken(String token) =>
      _invoke<void>('clearToken', {'token': token});

  @override
  Future<void> revoke(String account) =>
      _invoke<void>('revoke', {'account': account});
}

/// The Google authorization; tests override it with `FakeGoogleAuth`.
final googleAuthProvider = Provider<GoogleAuth>(
  (ref) => const ChannelGoogleAuth(),
);
