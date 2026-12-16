import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:brew_auth/brew_auth.dart';
import 'package:brew_auth/src/oauth/pkce.dart';
import 'package:brew_core/brew_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_gotrue.dart';

const _native = 'com.bufferbrew.test://login-callback';

const _anonFirst = BrewAuthOptions(
  anonymous: true,
  oauthProviders: [OAuthProvider.google, OAuthProvider.github],
  nativeRedirect: _native,
);

const _emailAndGoogle = BrewAuthOptions(
  emailPassword: true,
  oauthProviders: [OAuthProvider.google],
  nativeRedirect: _native,
);

void main() {
  late FakeGoTrue gotrue;
  late List<Uri> launched;
  late StreamController<Uri> links;

  setUp(() {
    gotrue = FakeGoTrue();
    launched = [];
    links = StreamController<Uri>.broadcast();
  });
  tearDown(() => links.close());

  BrewAuth make(
    BrewAuthOptions options, {
    TargetPlatform platform = TargetPlatform.android,
    bool isWeb = false,
    Uri? pageUrl,
    Future<bool> Function(Uri)? launch,
    SupabaseClient? client,
    http.Client? httpClient,
  }) {
    final auth = BrewAuth(
      client: client ?? gotrue.client(),
      config: config,
      options: options,
      platform: platform,
      isWeb: isWeb,
      pageUrl: pageUrl ?? Uri.parse('https://app.example.com/'),
      launch:
          launch ??
          (url) async {
            launched.add(url);
            return true;
          },
      deepLinks: () => links.stream,
      httpClient: httpClient ?? gotrue.http_,
    );
    addTearDown(auth.dispose);
    return auth;
  }

  group('anonymous-first', () {
    test('ensureSession signs in anonymously and notifies', () async {
      gotrue.answer(
        'POST /auth/v1/signup',
        sessionJson(id: 'anon-1', anonymous: true),
      );
      final auth = make(_anonFirst);
      var notified = 0;
      auth.addListener(() => notified++);

      expect(auth.phase, AuthPhase.signedOut);
      await auth.ensureSession();

      expect(auth.phase, AuthPhase.signedIn);
      expect(auth.isAnonymous, isTrue);
      expect(auth.isRealUser, isFalse);
      expect(auth.accountLabel, isNull);
      expect(notified, greaterThan(0));
    });

    test('falls back to the login screen when anonymous is disabled', () async {
      gotrue.answer('POST /auth/v1/signup', {
        'error_code': 'anonymous_provider_disabled',
        'msg': 'Anonymous sign-ins are disabled',
      }, status: 422);
      final auth = make(_anonFirst);

      await auth.ensureSession();
      expect(auth.phase, AuthPhase.signedOut);
    });

    test(
      'reads unknown while signing in, never a flash of signed-out',
      () async {
        gotrue.answer(
          'POST /auth/v1/signup',
          sessionJson(id: 'anon-1', anonymous: true),
        );
        final auth = make(_anonFirst);
        final phases = <AuthPhase>[];
        auth.addListener(() => phases.add(auth.phase));

        await auth.ensureSession();
        expect(phases.first, AuthPhase.unknown);
        expect(phases.last, AuthPhase.signedIn);
        expect(phases, isNot(contains(AuthPhase.signedOut)));
      },
    );

    test('on a web OAuth return, waits for the real session', () async {
      gotrue.answer(
        'POST /auth/v1/token?password',
        sessionJson(id: 'u1', email: 'kj@example.com'),
      );
      final auth = make(
        _anonFirst.copyWithEmail(),
        isWeb: true,
        pageUrl: Uri.parse('https://app.example.com/?code=abc'),
      );
      expect(auth.phase, AuthPhase.unknown);

      final ensured = auth.ensureSession();
      // The SDK finishing its exchange, stood in for by an email sign-in.
      await auth.signInWithEmail('kj@example.com', 'pw');
      await ensured;

      expect(auth.isRealUser, isTrue);
      expect(
        gotrue.requests.where((r) => r.url.path == '/auth/v1/signup'),
        isEmpty,
        reason: 'no anonymous sign-in raced the real one',
      );
    });

    test('a failed anonymous sign-in leaves the phase signed out', () async {
      gotrue.answer('POST /auth/v1/signup', {
        'error_code': 'unexpected_failure',
        'msg': 'boom',
      }, status: 500);
      final auth = make(_anonFirst);
      await expectLater(auth.ensureSession(), throwsA(isA<AuthException>()));
      expect(auth.phase, AuthPhase.signedOut);
    });

    test('is a no-op for apps that do not opt in', () async {
      final auth = make(_emailAndGoogle);
      await auth.ensureSession();
      expect(gotrue.requests, isEmpty);
    });

    test(
      'Android upgrade links the anonymous session to the new identity',
      () async {
        final anon = sessionJson(id: 'anon-1', anonymous: true);
        gotrue.answer('POST /auth/v1/signup', anon);
        gotrue.routes['POST /auth/v1/token?pkce'] = (req) {
          // The anonymous session rides along, so GoTrue links, not replaces.
          expect(
            req.headers['Authorization'],
            'Bearer ${anon['access_token']}',
          );
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['auth_code'], 'the-code');
          expect(
            Pkce.challengeFor(body['code_verifier'] as String),
            launched.single.queryParameters['code_challenge'],
          );
          return FakeGoTrue.json(
            sessionJson(
              id: 'anon-1',
              email: 'kj@example.com',
              refresh: 'r-google',
            ),
            200,
            req,
          );
        };

        final client = gotrue.client();
        // What supabase_flutter stores the session from.
        final events = <AuthState>[];
        final sub = client.auth.onAuthStateChange.listen(events.add);
        addTearDown(sub.cancel);
        final auth = make(_anonFirst, client: client);
        await auth.ensureSession();

        final done = auth.signInWithOAuth(OAuthProvider.google);
        await pumpEventQueue();
        expect(launched.single.path, '/auth/v1/authorize');
        expect(launched.single.queryParameters['redirect_to'], _native);
        // The SDK must leave this redirect alone while BrewAuth owns it.
        expect(
          BrewAuth.detectSessionInUri(Uri.parse('$_native?code=the-code')),
          isFalse,
        );

        links.add(Uri.parse('com.other.app://x?code=not-ours'));
        links.add(Uri.parse('$_native?code=the-code'));
        await done;

        expect(auth.isRealUser, isTrue);
        expect(auth.user?.id, 'anon-1', reason: 'same user, now with Google');
        expect(auth.accountLabel, 'kj@example.com');
        expect(events.last.session?.refreshToken, 'r-google');
        expect(
          BrewAuth.detectSessionInUri(Uri.parse('$_native?code=later')),
          isTrue,
          reason: 'released once the upgrade finishes',
        );
      },
    );

    test('a cancelled upgrade surfaces the provider error', () async {
      gotrue.answer(
        'POST /auth/v1/signup',
        sessionJson(id: 'anon-1', anonymous: true),
      );
      final auth = make(_anonFirst);
      await auth.ensureSession();

      final done = auth.signInWithOAuth(OAuthProvider.github);
      await pumpEventQueue();
      links.add(Uri.parse('$_native?error=access_denied'));

      await expectLater(done, throwsA(isA<AuthException>()));
      expect(auth.isAnonymous, isTrue);
    });
  });

  group('email and password', () {
    test('signs in and labels the account', () async {
      gotrue.answer(
        'POST /auth/v1/token?password',
        sessionJson(id: 'u1', email: 'kj@example.com', fullName: 'KJ'),
      );
      final auth = make(_emailAndGoogle);

      await auth.signInWithEmail(' kj@example.com ', 'pw');

      expect(auth.phase, AuthPhase.signedIn);
      expect(auth.isRealUser, isTrue);
      expect(auth.accountLabel, 'KJ');
      final body = jsonDecode(gotrue.requests.single.body) as Map;
      expect(body['email'], 'kj@example.com', reason: 'trimmed');
    });

    test('wrong password is an AuthException and stays signed out', () async {
      gotrue.answer('POST /auth/v1/token?password', {
        'error_code': 'invalid_credentials',
        'msg': 'Invalid login credentials',
      }, status: 400);
      final auth = make(_emailAndGoogle);

      await expectLater(
        auth.signInWithEmail('kj@example.com', 'nope'),
        throwsA(isA<AuthException>()),
      );
      expect(auth.phase, AuthPhase.signedOut);
    });

    test('sign-up awaiting email confirmation stays signed out', () async {
      gotrue.answer('POST /auth/v1/signup', {
        'id': 'u2',
        'aud': 'authenticated',
        'role': '',
        'email': 'new@example.com',
        'app_metadata': {},
        'user_metadata': {},
        'created_at': '2026-01-01T00:00:00Z',
      });
      final auth = make(_emailAndGoogle);

      final res = await auth.signUpWithEmail('new@example.com', 'pw123456');
      expect(res.session, isNull);
      expect(auth.phase, AuthPhase.signedOut);
    });

    test('sign out returns to signed out', () async {
      gotrue.answer(
        'POST /auth/v1/token?password',
        sessionJson(id: 'u1', email: 'kj@example.com'),
      );
      gotrue.routes['POST /auth/v1/logout'] = (req) =>
          http.Response('', 204, request: req);
      final auth = make(_emailAndGoogle);
      await auth.signInWithEmail('kj@example.com', 'pw');

      await auth.signOut();
      await pumpEventQueue();
      expect(auth.phase, AuthPhase.signedOut);
    });
  });

  group('OAuth routing per platform', () {
    test('Android, real user: SDK flow to the deep link', () async {
      final auth = make(_emailAndGoogle);
      await auth.signInWithOAuth(OAuthProvider.google);

      final url = launched.single;
      expect(url.path, '/auth/v1/authorize');
      expect(url.queryParameters['provider'], 'google');
      expect(url.queryParameters['redirect_to'], _native);
    });

    test('desktop: loopback redirect, exchanged here', () async {
      gotrue.answer(
        'POST /auth/v1/token?pkce',
        sessionJson(id: 'u9', email: 'desk@example.com'),
      );
      final auth = make(
        _emailAndGoogle,
        platform: TargetPlatform.macOS,
        launch: (url) async {
          launched.add(url);
          // The browser coming back to the loopback server.
          final back = url.queryParameters['redirect_to']!;
          expect(back, startsWith('http://localhost:'));
          // Real HTTP: the widget-test binding otherwise fakes HttpClient.
          unawaited(
            HttpOverrides.runWithHttpOverrides(
              () => http.get(Uri.parse('$back/?code=desk-code')),
              _RealHttp(),
            ),
          );
          return true;
        },
      );

      await auth.signInWithOAuth(OAuthProvider.google);

      expect(auth.isRealUser, isTrue);
      expect(auth.accountLabel, 'desk@example.com');
    });

    test(
      'Android with a loopback redirect uses that fixed port and links',
      () async {
        final anon = sessionJson(id: 'anon-1', anonymous: true);
        gotrue.answer('POST /auth/v1/signup', anon);
        gotrue.routes['POST /auth/v1/token?pkce'] = (req) {
          expect(
            req.headers['Authorization'],
            'Bearer ${anon['access_token']}',
          );
          return FakeGoTrue.json(
            sessionJson(id: 'anon-1', email: 'kj@example.com'),
            200,
            req,
          );
        };
        const port = 18899;
        final auth = make(
          const BrewAuthOptions(
            anonymous: true,
            oauthProviders: [OAuthProvider.github],
            nativeRedirect: 'http://localhost:$port',
          ),
          launch: (url) async {
            launched.add(url);
            final back = url.queryParameters['redirect_to']!;
            expect(back, 'http://localhost:$port');
            unawaited(
              HttpOverrides.runWithHttpOverrides(
                () => http.get(Uri.parse('$back/?code=loop-code')),
                _RealHttp(),
              ),
            );
            return true;
          },
        );
        await auth.ensureSession();

        await auth.signInWithOAuth(OAuthProvider.github);

        expect(auth.user?.id, 'anon-1', reason: 'upgraded, not replaced');
        expect(auth.isRealUser, isTrue);
      },
    );

    test('nativeLoopbackPort only for http localhost URLs', () {
      BrewAuthOptions o(String r) => BrewAuthOptions(nativeRedirect: r);
      expect(o('http://localhost:8899').nativeLoopbackPort, 8899);
      expect(o('http://127.0.0.1:8899').nativeLoopbackPort, 8899);
      expect(
        o('com.bufferbrew.brew://login-callback').nativeLoopbackPort,
        isNull,
      );
      expect(o('https://localhost:8899').nativeLoopbackPort, isNull);
      expect(o('http://example.com:8899').nativeLoopbackPort, isNull);
    });

    test('a browser that will not open is an error', () {
      final auth = make(_emailAndGoogle, launch: (_) async => false);
      expect(
        auth.signInWithOAuth(OAuthProvider.google),
        throwsA(isA<AuthException>()),
      );
    });
  });

  group('OAuth time limit', () {
    // Roomy enough for a real loopback round trip on a busy machine.
    const limit = Duration(seconds: 1);
    const guard = Duration(seconds: 6);
    final timedOut = isA<TimeoutException>().having(
      (e) => e.message,
      'message',
      'Sign-in timed out',
    );
    const desktop = BrewAuthOptions(
      oauthProviders: [OAuthProvider.google],
      oauthTimeout: limit,
    );
    const upgrade = BrewAuthOptions(
      anonymous: true,
      oauthProviders: [OAuthProvider.google],
      nativeRedirect: _native,
      oauthTimeout: limit,
    );

    Future<bool> comesBack(Uri url) async {
      final back = url.queryParameters['redirect_to']!;
      unawaited(
        HttpOverrides.runWithHttpOverrides(
          () => http.get(Uri.parse('$back/?code=c')),
          _RealHttp(),
        ),
      );
      return true;
    }

    /// Answers the first exchange only when told to, and later ones at once.
    (Completer<void> release, Completer<void> asked) stallFirstExchange(
      Map<String, Object?> first,
      Map<String, Object?> next,
    ) {
      final release = Completer<void>();
      final asked = Completer<void>();
      gotrue.routes['POST /auth/v1/token?pkce'] = (req) async {
        if (asked.isCompleted) return FakeGoTrue.json(next, 200, req);
        asked.complete();
        await release.future;
        return FakeGoTrue.json(first, 200, req);
      };
      return (release, asked);
    }

    test('desktop: a stalled exchange is aborted, and its late answer cannot '
        'replace a retry', () async {
      final (release, asked) = stallFirstExchange(
        sessionJson(id: 'late', email: 'late@example.com'),
        sessionJson(id: 'u2', email: 'retry@example.com'),
      );
      final spy = _AbortSpy(gotrue.http_);
      final client = gotrue.client();
      final auth = make(
        desktop,
        platform: TargetPlatform.macOS,
        launch: comesBack,
        client: client,
        httpClient: spy,
      );

      await expectLater(
        auth.signInWithOAuth(OAuthProvider.google).timeout(guard),
        throwsA(timedOut),
      );
      expect(asked.isCompleted, isTrue, reason: 'it was the exchange');
      await pumpEventQueue();
      expect(spy.aborted, 1);

      await auth.signInWithOAuth(OAuthProvider.google).timeout(guard);
      expect(auth.accountLabel, 'retry@example.com');
      expect(spy.aborted, 1, reason: 'a finished exchange is left alone');

      release.complete();
      await pumpEventQueue();
      expect(auth.accountLabel, 'retry@example.com');
      expect(client.auth.currentUser?.id, 'u2', reason: 'the SDK agrees');
    });

    test('desktop: a late answer with no retry signs nobody in', () async {
      final session = sessionJson(id: 'late', email: 'late@example.com');
      final (release, _) = stallFirstExchange(session, session);
      final client = gotrue.client();
      final auth = make(
        desktop,
        platform: TargetPlatform.macOS,
        launch: comesBack,
        client: client,
      );
      await expectLater(
        auth.signInWithOAuth(OAuthProvider.google).timeout(guard),
        throwsA(timedOut),
      );

      release.complete();
      await pumpEventQueue();
      expect(auth.phase, AuthPhase.signedOut);
      expect(client.auth.currentSession, isNull);
    });

    test('nothing is requested after the exchange', () async {
      gotrue.answer(
        'POST /auth/v1/token?pkce',
        sessionJson(id: 'u1', email: 'kj@example.com'),
      );
      final auth = make(
        desktop,
        platform: TargetPlatform.macOS,
        launch: comesBack,
      );
      await auth.signInWithOAuth(OAuthProvider.google).timeout(guard);
      expect(auth.isRealUser, isTrue);
      expect(
        gotrue.requests.single.url.queryParameters['grant_type'],
        'pkce',
        reason: 'a second request could land after the deadline',
      );
    });

    test('Android upgrade: a stalled exchange keeps the anonymous user and '
        'releases the redirect', () async {
      final session = sessionJson(id: 'anon-1', email: 'kj@example.com');
      final (release, asked) = stallFirstExchange(session, session);
      gotrue.answer(
        'POST /auth/v1/signup',
        sessionJson(id: 'anon-1', anonymous: true),
      );
      final auth = make(upgrade);
      await auth.ensureSession();

      final done = auth.signInWithOAuth(OAuthProvider.google).timeout(guard);
      final failed = expectLater(done, throwsA(timedOut));
      await pumpEventQueue();
      links.add(Uri.parse('$_native?code=c'));
      await failed;
      expect(asked.isCompleted, isTrue);

      release.complete();
      await pumpEventQueue();
      expect(auth.isAnonymous, isTrue);
      expect(
        BrewAuth.detectSessionInUri(Uri.parse('$_native?code=later')),
        isTrue,
      );
    });

    test('Android upgrade: an error link while the browser is still opening '
        'is reported, not lost', () async {
      gotrue.answer(
        'POST /auth/v1/signup',
        sessionJson(id: 'anon-1', anonymous: true),
      );
      final opened = Completer<bool>();
      final auth = make(upgrade, launch: (_) => opened.future);
      await auth.ensureSession();

      final done = auth.signInWithOAuth(OAuthProvider.google).timeout(guard);
      final failed = expectLater(done, throwsA(isA<AuthException>()));
      await pumpEventQueue();
      links.add(Uri.parse('$_native?error=access_denied'));
      await pumpEventQueue();
      opened.complete(true);
      await failed;
    });

    test('an answer after dispose is an error and stores no session', () async {
      final session = sessionJson(id: 'u1', email: 'kj@example.com');
      final (release, asked) = stallFirstExchange(session, session);
      final client = gotrue.client();
      final auth = BrewAuth(
        client: client,
        config: config,
        options: desktop,
        platform: TargetPlatform.macOS,
        isWeb: false,
        launch: comesBack,
        httpClient: gotrue.http_,
      );
      final done = auth.signInWithOAuth(OAuthProvider.google).timeout(guard);
      await asked.future;
      final failed = expectLater(done, throwsA(isA<AuthException>()));
      auth.dispose();
      release.complete();
      await failed;
      expect(client.auth.currentSession, isNull);
    });
  });

  group('web OAuth return', () {
    test('a code in the page URL holds the phase at unknown', () async {
      gotrue.answer(
        'POST /auth/v1/token?password',
        sessionJson(id: 'u1', email: 'kj@example.com'),
      );
      final auth = make(
        _emailAndGoogle,
        isWeb: true,
        pageUrl: Uri.parse('https://app.example.com/?code=abc'),
      );
      expect(auth.phase, AuthPhase.unknown);

      // Stands in for the SDK finishing its exchange.
      await auth.signInWithEmail('kj@example.com', 'pw');
      expect(auth.phase, AuthPhase.signedIn);
    });

    test('a plain page load is signed out straight away', () {
      final auth = make(_emailAndGoogle, isWeb: true);
      expect(auth.phase, AuthPhase.signedOut);
    });
  });

  test('native OAuth without a redirect is a clear error', () {
    final auth = make(
      const BrewAuthOptions(oauthProviders: [OAuthProvider.google]),
    );
    expect(
      auth.signInWithOAuth(OAuthProvider.google),
      throwsA(isA<StateError>()),
    );
  });

  test('detectSessionInUri matches the SDK heuristic otherwise', () {
    expect(BrewAuth.detectSessionInUri(Uri.parse('x://cb?code=1')), isTrue);
    expect(
      BrewAuth.detectSessionInUri(Uri.parse('https://a/#access_token=t')),
      isTrue,
    );
    expect(BrewAuth.detectSessionInUri(Uri.parse('x://cb?error=e')), isTrue);
    expect(
      BrewAuth.detectSessionInUri(Uri.parse('https://a/reader/1')),
      isFalse,
    );
  });

  group('Riverpod', () {
    test('authPhaseProvider follows sign-in', () async {
      gotrue.answer(
        'POST /auth/v1/token?password',
        sessionJson(id: 'u1', email: 'kj@example.com'),
      );
      final c = ProviderContainer(
        overrides: [
          brewClientProvider.overrideWithValue(gotrue.client()),
          brewConfigProvider.overrideWithValue(config),
          brewAuthOptionsProvider.overrideWithValue(_emailAndGoogle),
        ],
      );
      addTearDown(c.dispose);
      final phases = <AuthPhase>[];
      c.listen(
        authPhaseProvider,
        (_, p) => phases.add(p),
        fireImmediately: true,
      );

      await c.read(brewAuthProvider).signInWithEmail('kj@example.com', 'pw');
      await pumpEventQueue();

      expect(phases, [AuthPhase.signedOut, AuthPhase.signedIn]);
      expect(c.read(isRealUserProvider), isTrue);
      expect(c.read(accountLabelProvider), 'kj@example.com');
    });
  });

  testWidgets('BrewAuthGate swaps on sign-in', (tester) async {
    gotrue.answer(
      'POST /auth/v1/token?password',
      sessionJson(id: 'u1', email: 'kj@example.com'),
    );
    final auth = make(_emailAndGoogle);
    await tester.pumpWidget(
      MaterialApp(
        home: BrewAuthGate(
          auth: auth,
          signedIn: (_) => const Text('home'),
          signedOut: (_) => const Text('login'),
        ),
      ),
    );
    expect(find.text('login'), findsOneWidget);

    await tester.runAsync(() => auth.signInWithEmail('kj@example.com', 'pw'));
    await tester.pump();
    expect(find.text('home'), findsOneWidget);
  });
}

class _RealHttp extends HttpOverrides {}

extension on BrewAuthOptions {
  /// Anonymous-first plus email, for tests that need a real sign-in path.
  BrewAuthOptions copyWithEmail() => BrewAuthOptions(
    emailPassword: true,
    anonymous: anonymous,
    oauthProviders: oauthProviders,
    nativeRedirect: nativeRedirect,
  );
}

/// [MockClient] ignores aborts, so count them on the way past.
class _AbortSpy extends http.BaseClient {
  _AbortSpy(this._inner);

  final http.Client _inner;
  int aborted = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    if (request case http.Abortable(:final abortTrigger?)) {
      unawaited(abortTrigger.then((_) => aborted++));
    }
    return _inner.send(request);
  }
}
