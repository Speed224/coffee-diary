import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import '../export/app_version.dart';

// The only network file besides the Drive client (ADR-0043; guard test).
// Dart's HttpClient reads neither Android's Network Security Config nor iOS
// ATS, so the HTTPS policy is enforced here.

/// Why a download failed.
enum FetchFailure {
  /// No connection (DNS, socket, reset).
  offline,

  /// No answer in time, or the fetch was cancelled.
  timeout,

  /// Not `https://` (also a redirect to http, or too many redirects).
  insecure,

  /// HTTP 404.
  notFound,

  /// Any other non-2xx status.
  httpStatus,

  /// The body is larger than allowed.
  tooLarge,

  /// The TLS handshake failed (certificate).
  tls,
}

/// A failed download.
class FetchException implements Exception {
  /// Creates the exception; [status] for [FetchFailure.httpStatus] and
  /// [FetchFailure.notFound].
  const FetchException(this.failure, {this.status});

  /// What went wrong.
  final FetchFailure failure;

  /// The HTTP status, when there was one.
  final int? status;

  @override
  String toString() => 'FetchException($failure, $status)';
}

/// Downloads public files over HTTPS (ADR-0043). Tests use a fake.
abstract interface class HttpsFetcher {
  /// GETs [uri]; throws [FetchException]. Never follows a redirect to http.
  Future<Uint8List> get(Uri uri, {required int maxBytes});

  /// Aborts requests in flight (Cancel); later calls throw
  /// `FetchException(timeout)`.
  void close();
}

/// Most redirects followed for one file.
const int maxRedirects = 3;

/// Checks that [uri] may be fetched: `https` with a host and no user info.
/// Throws [FetchException] (`insecure`).
void checkFetchUri(Uri uri) {
  if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
    throw const FetchException(FetchFailure.insecure);
  }
}

/// The redirect policy (pure): the target of a `Location` header [location]
/// read at [from], as hop number [hop] (1-based). Throws [FetchException]
/// (`insecure`) for a non-https target or more than [maxRedirects] hops.
Uri redirectTarget(Uri from, String? location, int hop) {
  if (location == null || hop > maxRedirects) {
    throw const FetchException(FetchFailure.insecure);
  }
  final target = from.resolve(location);
  checkFetchUri(target);
  return target;
}

/// [HttpsFetcher] on `dart:io`'s [HttpClient]: no cookies, no credentials, a
/// generic User-Agent, redirects followed by hand, size and time limits.
class IoHttpsFetcher implements HttpsFetcher {
  /// Creates a fetcher with one client; [close] ends it.
  IoHttpsFetcher({
    this.connectionTimeout = const Duration(seconds: 15),
    this.responseTimeout = const Duration(seconds: 30),
  }) : _client = HttpClient()
         ..connectionTimeout = connectionTimeout
         ..autoUncompress = true
         ..userAgent = 'CoffeeDiary/$appVersion';

  /// Time to open a connection.
  final Duration connectionTimeout;

  /// Time for headers and body of one response.
  final Duration responseTimeout;

  final HttpClient _client;
  bool _closed = false;

  @override
  Future<Uint8List> get(Uri uri, {required int maxBytes}) async {
    if (_closed) throw const FetchException(FetchFailure.timeout);
    checkFetchUri(uri);
    var current = uri;
    for (var hop = 0; ; hop++) {
      try {
        final response = await _open(current).timeout(responseTimeout);
        if (response.isRedirect) {
          await response.drain<void>();
          current = redirectTarget(
            current,
            response.headers.value(HttpHeaders.locationHeader),
            hop + 1,
          );
          continue;
        }
        if (response.statusCode == HttpStatus.notFound) {
          await response.drain<void>();
          throw const FetchException(FetchFailure.notFound, status: 404);
        }
        if (response.statusCode < 200 || response.statusCode >= 300) {
          await response.drain<void>();
          throw FetchException(
            FetchFailure.httpStatus,
            status: response.statusCode,
          );
        }
        return await _read(response, maxBytes).timeout(responseTimeout);
      } on FetchException {
        rethrow;
      } on TimeoutException {
        throw const FetchException(FetchFailure.timeout);
      } on HandshakeException {
        throw const FetchException(FetchFailure.tls);
      } on SocketException {
        throw FetchException(
          _closed ? FetchFailure.timeout : FetchFailure.offline,
        );
      } on HttpException {
        throw FetchException(
          _closed ? FetchFailure.timeout : FetchFailure.offline,
        );
      } on StateError {
        // The client was closed while the request was being opened.
        throw const FetchException(FetchFailure.timeout);
      }
    }
  }

  Future<HttpClientResponse> _open(Uri uri) async {
    final request = await _client.getUrl(uri);
    request
      ..followRedirects = false
      ..persistentConnection = false;
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    return request.close();
  }

  Future<Uint8List> _read(HttpClientResponse response, int maxBytes) async {
    final declared = response.contentLength;
    if (declared > maxBytes &&
        response.compressionState ==
            HttpClientResponseCompressionState.notCompressed) {
      throw const FetchException(FetchFailure.tooLarge);
    }
    final out = BytesBuilder(copy: false);
    await for (final chunk in response) {
      out.add(chunk);
      if (out.length > maxBytes) {
        throw const FetchException(FetchFailure.tooLarge);
      }
    }
    return out.takeBytes();
  }

  @override
  void close() {
    _closed = true;
    _client.close(force: true);
  }
}
