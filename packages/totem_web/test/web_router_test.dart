// ignore_for_file: depend_on_referenced_packages
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:checks/checks.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/models/join_response.dart';
import 'package:totem_core/core/api/api_client/models/profile_avatar_type_enum.dart';
import 'package:totem_core/core/api/api_client/models/user_schema.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_screen.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_state.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_web/core/navigation/web_router.dart';
import 'package:totem_web/core/navigation/browser_environment.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

class _FakeBrowserEnvironment implements BrowserEnvironment {
  @override
  Uri get currentUri => Uri.parse('https://totem.org/room/');

  @override
  Uri? get entrypointBaseUri => Uri.parse('https://cdn.totem.org/web/1234/');

  String? title;
  bool reloaded = false;
  bool tabCloseConfirmationEnabled = false;

  @override
  void setDocumentTitle(String title) => this.title = title;

  @override
  void reload() => reloaded = true;

  @override
  void setTabCloseConfirmationEnabled(bool enabled) {
    tabCloseConfirmationEnabled = enabled;
  }

  void Function()? pageExitHandler;

  @override
  void setPageExitHandler(void Function()? onExit) => pageExitHandler = onExit;
}

class _FakeUrlLauncher extends UrlLauncherPlatform {
  final launches = <({String url, String? window})>[];
  bool launchResult = true;
  Object? launchError;

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launch(
    String url, {
    required bool useSafariVC,
    required bool useWebView,
    required bool enableJavaScript,
    required bool enableDomStorage,
    required bool universalLinksOnly,
    required Map<String, String> headers,
    String? webOnlyWindowName,
  }) async {
    launches.add((url: url, window: webOnlyWindowName));
    if (launchError case final error?) throw error;
    return launchResult;
  }
}

class _FakeSessionRepository extends SessionRepository {
  _FakeSessionRepository(super.ref);

  @override
  Future<JoinResponse> joinSession(String slug) =>
      Future.error(Exception('test'));
}

class _FakePreJoinMediaController extends PreJoinMediaController {
  @override
  PreJoinMediaState build(String sessionSlug) => const PreJoinMediaState(
    preferences: PreJoinMediaPreferences(isCameraOn: false, isMicOn: false),
    camera: PreJoinCaptureState(phase: PreJoinCapturePhase.disabled),
    microphone: PreJoinCaptureState(phase: PreJoinCapturePhase.disabled),
  );
}

/// A minimal [AuthController] fake used in web router tests.
class _FakeAuthController extends AuthController {
  _FakeAuthController(this.fakeState);

  final AuthState fakeState;
  final StreamController<AuthState> _controller =
      StreamController<AuthState>.broadcast();

  @override
  AuthState build() {
    ref.onDispose(() async {
      await _controller.close();
    });
    _controller.add(fakeState);
    return fakeState;
  }

  @override
  Stream<AuthState> get authStateChanges => _controller.stream;

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  bool get isAuthenticated => fakeState.status == AuthStatus.authenticated;

  @override
  Future<void> logout() async {}

  @override
  UserSchema? get user => fakeState.user;
}

final _fakeUser = UserSchema(
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  email: 'test@totem.org',
  dateCreated: DateTime(2024),
);

List<dynamic> _sessionRouteOverrides(String slug) => [
  sessionRepositoryProvider.overrideWith(_FakeSessionRepository.new),
  sessionProvider(slug).overrideWith((_) async => throw Exception('test')),
  preJoinMediaControllerProvider(
    slug,
  ).overrideWith(_FakePreJoinMediaController.new),
];

/// Creates a test widget tree with a [ProviderScope] and [GoRouter].
Future<GoRouter> _pumpTestRouter(
  WidgetTester tester, {
  required AuthState authState,
  List<dynamic> overrides = const [],
}) async {
  GoRouter? router;
  final routerOwner = WebTotemRouter(browser: _FakeBrowserEnvironment());

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(
          () => _FakeAuthController(authState),
        ),
        ...overrides,
      ],
      child: Consumer(
        builder: (context, ref, _) {
          router ??= routerOwner.createRouter(ref);
          return MaterialApp.router(routerConfig: router!);
        },
      ),
    ),
  );

  await tester.pump();
  final testRouter = router!;
  addTearDown(() async {
    routerOwner.dispose();
    testRouter.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
  return testRouter;
}

void main() {
  late UrlLauncherPlatform originalUrlLauncher;
  late _FakeUrlLauncher urlLauncher;

  setUp(() {
    originalUrlLauncher = UrlLauncherPlatform.instance;
    urlLauncher = _FakeUrlLauncher();
    UrlLauncherPlatform.instance = urlLauncher;
  });

  tearDown(() {
    UrlLauncherPlatform.instance = originalUrlLauncher;
  });

  setUp(() {
    AppConfig.instance = AppConfig(
      environment: Environment.development,
      apiUrl: 'https://totem.org/',
      liveKitUrl: 'https://livekit.totem.org/',
      maxPinAttempts: 5,
      vapidKey: null,
      analyticsEnabled: false,
      sentryDsn: null,
      posthogApiKey: null,
      posthogHost: 'https://us.i.posthog.com',
      privacyPolicyUrl: Uri.parse('https://totem.org/privacy/'),
      termsOfServiceUrl: Uri.parse('https://totem.org/tos/'),
      communityGuidelinesUrl: Uri.parse('https://totem.org/guidelines/'),
    );
    TotemRouter.instance = WebTotemRouter(browser: _FakeBrowserEnvironment());
  });

  group('buildHomeUrl', () {
    final router = WebTotemRouter(browser: _FakeBrowserEnvironment());
    test('returns correct URLs for each HomeRoute', () {
      check(
        router.buildHomeUrl(HomeRoutes.home),
      ).equals('https://totem.org/users/dashboard/');
      check(
        router.buildHomeUrl(HomeRoutes.spaces),
      ).equals('https://totem.org/spaces/');
      check(
        router.buildHomeUrl(HomeRoutes.blog),
      ).equals('https://totem.org/blog/');
      check(
        router.buildHomeUrl(HomeRoutes.profile),
      ).equals('https://totem.org/users/profile/');
    });
  });

  test('tab-close confirmation follows the requested state', () {
    final browser = _FakeBrowserEnvironment();
    final router = WebTotemRouter(browser: browser);
    router.setTabCloseConfirmationEnabled(true);
    check(browser.tabCloseConfirmationEnabled).isTrue();
    router.setTabCloseConfirmationEnabled(false);
    check(browser.tabCloseConfirmationEnabled).isFalse();
  });

  testWidgets('rejoining a session disables close confirmation and reloads', (
    tester,
  ) async {
    final browser = _FakeBrowserEnvironment();
    final router = WebTotemRouter(browser: browser);
    await tester.pumpWidget(
      Builder(builder: (context) => const SizedBox.shrink()),
    );

    router.setTabCloseConfirmationEnabled(true);
    await router.toSpaceSessionForRejoin(
      tester.element(find.byType(Builder)),
      'space',
      'session',
    );

    check(browser.tabCloseConfirmationEnabled).isFalse();
    check(browser.reloaded).isTrue();
    check(urlLauncher.launches).isEmpty();
  });

  group('browser navigation failures', () {
    testWidgets('reports a false launch result', (tester) async {
      urlLauncher.launchResult = false;
      final reports =
          <({Object error, StackTrace? stackTrace, String message})>[];
      final router = WebTotemRouter(
        browser: _FakeBrowserEnvironment(),
        onNavigationError: (error, stackTrace, message) {
          reports.add((error: error, stackTrace: stackTrace, message: message));
        },
      );
      await tester.pumpWidget(
        Builder(builder: (context) => const SizedBox.shrink()),
      );

      await router.toSpaceSession(
        tester.element(find.byType(Builder)),
        'space',
        'session',
      );

      check(reports).length.equals(1);
      check(reports.single.error).isA<StateError>();
      check(reports.single.message).equals('Browser navigation failed');
    });

    testWidgets('reports a thrown launch failure', (tester) async {
      final error = Exception('launcher failed');
      urlLauncher.launchError = error;
      final reports =
          <({Object error, StackTrace? stackTrace, String message})>[];
      final router = WebTotemRouter(
        browser: _FakeBrowserEnvironment(),
        onNavigationError: (error, stackTrace, message) {
          reports.add((error: error, stackTrace: stackTrace, message: message));
        },
      );
      await tester.pumpWidget(
        Builder(builder: (context) => const SizedBox.shrink()),
      );

      await router.toSpaceSession(
        tester.element(find.byType(Builder)),
        'space',
        'session',
      );

      check(reports).length.equals(1);
      check(reports.single.error).equals(error);
      check(reports.single.stackTrace).isNotNull();
      check(reports.single.message).equals(
        'Browser navigation failed: https://totem.org/spaces/session/session',
      );
    });
  });

  test('clearing a page exit handler keeps a newer one', () {
    final browser = _FakeBrowserEnvironment();
    final router = WebTotemRouter(browser: browser);
    void older() {}
    void newer() {}

    router
      ..setPageExitHandler(older)
      ..setPageExitHandler(newer)
      ..clearPageExitHandler(older);
    check(browser.pageExitHandler).equals(newer);

    router.clearPageExitHandler(newer);
    check(browser.pageExitHandler).isNull();
  });

  group('GoRouter route configuration', () {
    testWidgets('has routes for / and /:slug', (tester) async {
      final router = await _pumpTestRouter(
        tester,
        authState: AuthState.initial(),
      );

      final routes = router.configuration.routes;
      check(routes).length.equals(3);
      check((routes[0] as GoRoute).path).equals('/');
      check((routes[1] as GoRoute).path).equals('/__version');
      check((routes[2] as GoRoute).path).equals('/:slug');
    });

    testWidgets(
      '/:slug route captures the slug path parameter',
      (tester) async {
        const slug = 'test-session';
        final router = await _pumpTestRouter(
          tester,
          authState: AuthState.authenticated(user: _fakeUser),
          overrides: [..._sessionRouteOverrides(slug)],
        );

        router.go('/$slug');
        await tester.pump();

        check(router.state.uri.path).equals('/$slug');
        check(router.state.pathParameters['slug']).equals(slug);
      },
      experimentalLeakTesting: LeakTesting.settings.withIgnored(
        classes: <String>['TextPainter'],
      ),
    );

    testWidgets('/__version shows where the app was loaded from', (
      tester,
    ) async {
      final router = await _pumpTestRouter(
        tester,
        authState: AuthState.initial(),
      );

      router.go('/__version');
      await tester.pumpAndSettle();

      check(
        tester.widgetList(
          find.text('Loaded from: https://cdn.totem.org/web/1234/'),
        ),
      ).length.equals(1);
    });

    testWidgets('/ route matches the root path', (tester) async {
      final router = await _pumpTestRouter(
        tester,
        authState: AuthState.initial(),
      );

      router.go('/');
      await tester.pump();

      check(router.state.uri.path).equals('/');
    });
  });

  group('Auth-based redirect behavior', () {
    testWidgets(
      '/:slug shows redirect screen when unauthenticated',
      (tester) async {
        const slug = 'test-session';
        final router = await _pumpTestRouter(
          tester,
          authState: AuthState.unauthenticated(),
          overrides: [..._sessionRouteOverrides(slug)],
        );

        router.go('/$slug');
        await tester.pump();

        // _WebRedirectScreen displays a Scaffold.
        check(tester.widgetList(find.byType(Scaffold))).length.equals(1);
        // PreJoinScreen must NOT be shown.
        check(tester.widgetList(find.byType(PreJoinScreen))).length.equals(0);
      },
      experimentalLeakTesting: LeakTesting.settings.withIgnored(
        classes: <String>['TextPainter'],
      ),
    );

    testWidgets('/ (root) shows redirect screen regardless of auth state', (
      tester,
    ) async {
      final router = await _pumpTestRouter(
        tester,
        authState: AuthState.initial(),
      );

      router.go('/');
      await tester.pump();

      // Root always redirects to origin via the redirect screen.
      check(tester.widgetList(find.byType(Scaffold))).length.equals(1);
      check(
        urlLauncher.launches,
      ).deepEquals([(url: 'https://totem.org/', window: '_self')]);
    });
  });
}
