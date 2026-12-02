import 'dart:io';

import 'package:coffee_diary/core/sync/https_fetcher.dart';
import 'package:flutter_test/flutter_test.dart';

Matcher _fails(FetchFailure f) =>
    throwsA(isA<FetchException>().having((e) => e.failure, 'failure', f));

/// The HTTPS policy, without the network (ADR-0043; loopback only).
void main() {
  test('http:// and user info are refused before connecting', () async {
    final fetcher = IoHttpsFetcher(connectionTimeout: Duration.zero);
    addTearDown(fetcher.close);
    await expectLater(
      fetcher.get(Uri.parse('http://example.com/m.json'), maxBytes: 10),
      _fails(FetchFailure.insecure),
    );
    await expectLater(
      fetcher.get(Uri.parse('https://u:p@example.com/m.json'), maxBytes: 10),
      _fails(FetchFailure.insecure),
    );
  });

  test('redirects: https only, at most 3 hops, relative ones resolve', () {
    final from = Uri.parse('https://a.com/data/manifest.json');
    expect(
      redirectTarget(from, '/other/m.json', 1).toString(),
      'https://a.com/other/m.json',
    );
    expect(redirectTarget(from, 'https://b.com/m.json', 3).host, 'b.com');
    expect(
      () => redirectTarget(from, 'http://a.com/m.json', 1),
      _fails(FetchFailure.insecure),
    );
    expect(
      () => redirectTarget(from, 'https://a.com/m.json', 4),
      _fails(FetchFailure.insecure),
    );
    expect(() => redirectTarget(from, null, 1), _fails(FetchFailure.insecure));
  });

  test('a TLS failure is `tls`, not an unexpected error', () async {
    // A plain-HTTP server on loopback: the TLS handshake cannot succeed.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((r) => r.response.close());
    final fetcher = IoHttpsFetcher();
    addTearDown(fetcher.close);
    await expectLater(
      fetcher.get(
        Uri.parse('https://127.0.0.1:${server.port}/m.json'),
        maxBytes: 10,
      ),
      _fails(FetchFailure.tls),
    );
  });
}
