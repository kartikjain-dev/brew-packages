import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:brew_auth/src/oauth/deadline.dart';
import 'package:brew_auth/src/oauth/loopback.dart';
import 'package:brew_auth/src/oauth/pkce.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_gotrue.dart' show sessionJson;

/// Ours, not the test's own guard `timeout`, whose message is different.
final _signInTimedOut = isA<TimeoutException>().having(
  (e) => e.message,
  'message',
  'Sign-in timed out',
);

void main() {
  group('Pkce', () {
    test('matches the RFC 7636 appendix B vector', () {
      expect(
        Pkce.challengeFor('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
    });

    test('generates unpadded url-safe values', () {
      final p = Pkce.generate();
      expect(p.verifier, matches(RegExp(r'^[A-Za-z0-9_-]{43,128}$')));
      expect(p.challenge, Pkce.challengeFor(p.verifier));
    });
  });

  test('authorizeUrl keeps any base path and sends S256', () {
    final p = Pkce.generate();
    final url = authorizeUrl(
      supabaseUrl: 'https://example.com/supabase/',
      provider: OAuthProvider.github,
      redirectTo: 'http://localhost:1234',
      pkce: p,
    );
    expect(url.path, '/supabase/auth/v1/authorize');
    expect(url.queryParameters, {
      'provider': 'github',
      'code_challenge': p.challenge,
      'code_challenge_method': 'S256',
      'redirect_to': 'http://localhost:1234',
    });
  });

  group('exchangePkceCode', () {
    test('attaches the current session so GoTrue links identities', () async {
      late http.Request seen;
      final session = await exchangePkceCode(
        client: MockClient((req) async {
          seen = req;
          return http.Response(
            jsonEncode({
              ...sessionJson(id: 'u1', refresh: 'r2'),
              'provider_token': 'google-secret',
              'provider_refresh_token': 'google-refresh',
            }),
            200,
          );
        }),
        supabaseUrl: 'https://abc.supabase.co',
        anonKey: 'anon',
        code: 'the-code',
        verifier: 'the-verifier',
        currentAccessToken: 'anon-session',
      );
      expect(session.refreshToken, 'r2');
      expect(session.user.id, 'u1');
      expect(session.providerToken, isNull);
      expect(session.providerRefreshToken, isNull);
      expect(seen.url.toString(), endsWith('/auth/v1/token?grant_type=pkce'));
      expect(seen.headers['Authorization'], 'Bearer anon-session');
      expect(seen.headers['apikey'], 'anon');
      expect(jsonDecode(seen.body), {
        'auth_code': 'the-code',
        'code_verifier': 'the-verifier',
      });
    });

    test('a non-200 is an AuthException', () {
      expect(
        exchangePkceCode(
          client: MockClient((_) async => http.Response('bad code', 400)),
          supabaseUrl: 'https://abc.supabase.co',
          anonKey: 'anon',
          code: 'c',
          verifier: 'v',
        ),
        throwsA(isA<AuthException>()),
      );
    });

    test('the abort trigger drops a stalled request', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final client = http.Client();
      addTearDown(client.close);
      final abort = Completer<void>();
      // Takes the request and never answers.
      server.listen((_) => abort.complete());

      await expectLater(
        exchangePkceCode(
          client: client,
          supabaseUrl: 'http://localhost:${server.port}',
          anonKey: 'anon',
          code: 'c',
          verifier: 'v',
          abortTrigger: abort.future,
        ).timeout(const Duration(seconds: 3)),
        throwsA(isA<http.RequestAbortedException>()),
      );
    });
  });

  group('SignInDeadline', () {
    test('is one limit for all steps, and starts none after it', () async {
      final deadline = SignInDeadline(const Duration(milliseconds: 400));
      Future<void> step() =>
          Future<void>.delayed(const Duration(milliseconds: 250));

      await deadline.bound(step);
      // Within a fresh 400 ms, but not within what is left.
      await expectLater(deadline.bound(step), throwsA(_signInTimedOut));

      var started = false;
      await expectLater(
        deadline.bound(() async => started = true),
        throwsA(_signInTimedOut),
      );
      expect(started, isFalse);
    });
  });

  group('codeFromRedirect', () {
    test('code, provider error, or nothing', () {
      expect(codeFromRedirect(Uri.parse('x://cb?code=abc')), 'abc');
      expect(codeFromRedirect(Uri.parse('x://cb')), isNull);
      expect(
        () => codeFromRedirect(
          Uri.parse('x://cb?error=access_denied&error_description=Nope'),
        ),
        throwsA(
          isA<AuthException>().having(
            (e) => e.message,
            'message',
            contains('Nope'),
          ),
        ),
      );
    });
  });

  group('runLoopbackRedirect', () {
    /// Plays the browser: follows the redirect once it's handed out.
    Future<void> Function(String) browser(
      String query,
      Completer<String> page,
    ) => (redirectTo) async {
      unawaited(
        http
            .get(Uri.parse('$redirectTo/?$query'))
            .then((r) => page.complete(r.body)),
      );
    };

    test('returns what complete returns and tells the tab it worked', () async {
      final page = Completer<String>();
      final result = await runLoopbackRedirect<String>(
        launch: browser('code=abc', page),
        complete: (cb) async => cb.queryParameters['code']!,
        deadline: SignInDeadline(const Duration(seconds: 5)),
        appName: 'BrewWire',
      );
      expect(result, 'abc');
      expect(await page.future, contains('Signed in to BrewWire'));
    });

    test('a failing complete is rethrown and the tab says so', () async {
      final page = Completer<String>();
      await expectLater(
        runLoopbackRedirect<String>(
          launch: browser('error=denied', page),
          complete: (_) async => throw const AuthException('denied'),
          deadline: SignInDeadline(const Duration(seconds: 5)),
          appName: '<b>x</b>',
        ),
        throwsA(isA<AuthException>()),
      );
      final body = await page.future;
      expect(body, contains('failed'));
      expect(body, isNot(contains('<b>x</b>')), reason: 'appName is escaped');
    });

    test('times out when the browser never comes back', () {
      expect(
        runLoopbackRedirect<String>(
          launch: (_) async {},
          complete: (_) async => 'never',
          deadline: SignInDeadline(const Duration(milliseconds: 100)),
          appName: 'x',
        ),
        throwsA(isA<TimeoutException>()),
      );
    });

    test('times out when the browser never opens', () {
      expect(
        runLoopbackRedirect<String>(
          launch: (_) => Completer<void>().future,
          complete: (_) async => 'never',
          deadline: SignInDeadline(const Duration(milliseconds: 100)),
          appName: 'x',
        ).timeout(const Duration(seconds: 3)),
        throwsA(_signInTimedOut),
      );
    });

    test('times out when complete stalls, tells the tab and closes', () async {
      final page = Completer<String>();
      late Uri server;
      await expectLater(
        runLoopbackRedirect<String>(
          launch: (redirectTo) {
            server = Uri.parse(redirectTo);
            return browser('code=abc', page)(redirectTo);
          },
          complete: (_) => Completer<String>().future,
          deadline: SignInDeadline(const Duration(milliseconds: 300)),
          appName: 'x',
        ).timeout(const Duration(seconds: 3)),
        throwsA(_signInTimedOut),
      );
      expect(await page.future, contains('failed'));
      await expectLater(http.get(server), throwsA(isA<http.ClientException>()));
    });

    test('a callback request that never ends cannot hold it open', () async {
      late Socket tab;
      var completing = false;
      final dropped = Completer<void>();
      await expectLater(
        runLoopbackRedirect<String>(
          launch: (redirectTo) async {
            tab = await Socket.connect('localhost', Uri.parse(redirectTo).port);
            tab.listen(
              (_) {},
              onDone: dropped.complete,
              onError: (_) {},
              cancelOnError: false,
            );
            // Promises a body and never sends it.
            tab.write(
              'POST /?code=abc HTTP/1.1\r\nHost: localhost\r\n'
              'Content-Length: 10\r\n\r\n',
            );
            await tab.flush();
          },
          complete: (_) {
            completing = true;
            return Completer<String>().future;
          },
          deadline: SignInDeadline(const Duration(seconds: 1)),
          appName: 'x',
        ).timeout(const Duration(seconds: 6)),
        throwsA(_signInTimedOut),
      );
      expect(completing, isTrue, reason: 'it timed out with the tab waiting');
      await dropped.future.timeout(const Duration(seconds: 3));
      tab.destroy();
    });
  });
}
