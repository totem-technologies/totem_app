// ignore_for_file: depend_on_referenced_packages
library;

import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_media_controller.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_screen.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_state.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_web/core/navigation/browser_environment.dart';
import 'package:totem_web/core/navigation/web_router.dart';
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
    return true;
  }
}

class _FakeMessagesRepository extends MessagesRepository {
  final openedRecipients = <String>[];
  final inboxRequests = <int>[];
  final readAcknowledgements = <String>[];
  bool failOpen = false;
  Completer<void>? openGate;

  static final _conversation = ConversationSummarySchema(
    id: 'keeper-conversation',
    peer: const PeerSchema(
      name: 'Morgan Keeper',
      slug: 'keeper',
      profileAvatarSeed: null,
      profileImage: null,
    ),
    lastMessage: null,
    latestActivityAt: null,
    historyUpdatedAt: DateTime(2024),
    isUnread: false,
    canSend: true,
  );

  @override
  Future<ConversationPageSchema> getInbox({
    int page = 1,
    int perPage = 50,
  }) async {
    inboxRequests.add(page);
    return ConversationPageSchema(
      count: 1,
      items: [_conversation.copyWith(isUnread: true)],
      totalUnreadCount: 1,
    );
  }

  @override
  Future<void> markAsRead(String conversationId) async {
    readAcknowledgements.add(conversationId);
  }

  @override
  Future<ConversationSummarySchema> openConversation(
    String recipientSlug,
  ) async {
    openedRecipients.add(recipientSlug);
    await openGate?.future;
    if (failOpen) throw StateError('open failed');
    return _conversation;
  }

  @override
  Future<ConversationSummarySchema> getConversation(
    String conversationId,
  ) async => _conversation;

  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => const MessagePageSchema(count: 0, items: []);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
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
  _FakeAuthController(this._fakeState);

  void update(AuthState next) {
    _fakeState = next;
    state = next;
    _controller.add(next);
  }

  AuthState _fakeState;
  final StreamController<AuthState> _controller =
      StreamController<AuthState>.broadcast();

  @override
  AuthState build() {
    ref.onDispose(() async {
      await _controller.close();
    });
    _controller.add(_fakeState);
    return _fakeState;
  }

  @override
  Stream<AuthState> get authStateChanges => _controller.stream;

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  bool get isAuthenticated => _fakeState.status == AuthStatus.authenticated;

  @override
  Future<void> logout() async {}

  @override
  UserSchema? get user => _fakeState.user;
}

final _fakeUser = UserSchema(
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  isMessagingKeeper: false,
  email: 'test@totem.org',
  dateCreated: DateTime(2024),
  slug: const Omittable('test-user'),
);

SessionDetailSchema _sessionDetail() => SessionDetailSchema(
  slug: 'test-session',
  title: 'Test session',
  space: MobileSpaceDetailSchema(
    slug: 'space',
    title: 'Space',
    imageLink: null,
    shortDescription: 'Test',
    content: '',
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      dateCreated: DateTime(2024),
      slug: const Omittable('keeper'),
      name: const Omittable('Morgan Keeper'),
    ),
    category: null,
    subscribers: 0,
    recurring: null,
    price: 0,
    nextEvents: const [],
  ),
  content: 'Session details',
  seatsLeft: 4,
  duration: 60,
  start: DateTime(2024),
  attending: true,
  open: true,
  started: true,
  cancelled: false,
  joinable: true,
  ended: false,
  rsvpUrl: '',
  joinUrl: null,
  subscribeUrl: '',
  calLink: '',
  subscribed: false,
  userTimezone: null,
  meetingProvider: MeetingProviderEnum.livekit,
  canMessageKeeper: true,
);

List<dynamic> _sessionRouteOverrides(String slug) => [
  sessionTokenProvider(slug).overrideWith((_) async => throw Exception('test')),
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
  void Function(_FakeAuthController)? captureAuthController,
}) async {
  GoRouter? router;
  final routerOwner = WebTotemRouter(browser: _FakeBrowserEnvironment());

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() {
          final controller = _FakeAuthController(authState);
          captureAuthController?.call(controller);
          return controller;
        }),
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

    testWidgets(
      'Keeper contact opens shared thread and closing returns to pre-join',
      (tester) async {
        const slug = 'test-session';
        final messages = _FakeMessagesRepository();

        late _FakeAuthController authController;
        final router = await _pumpTestRouter(
          tester,
          authState: AuthState.unauthenticated(),
          captureAuthController: (controller) => authController = controller,
          overrides: [
            sessionTokenProvider(
              slug,
            ).overrideWith((_) async => throw Exception('recoverable')),
            sessionProvider(slug).overrideWith((_) async => _sessionDetail()),
            preJoinMediaControllerProvider(
              slug,
            ).overrideWith(_FakePreJoinMediaController.new),
            messagesRepositoryProvider.overrideWithValue(messages),
          ],
        );
        router.go('/$slug');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        check(find.text('Message Keeper').evaluate()).isEmpty();
        check(messages.openedRecipients).isEmpty();

        authController.update(AuthState.authenticated(user: _fakeUser));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        check(find.text('Message Keeper').evaluate()).length.equals(1);
        messages.openGate = Completer<void>();
        await tester.tap(find.text('Message Keeper'));
        await tester.tap(find.text('Message Keeper'));
        check(messages.openedRecipients).deepEquals(['keeper']);
        messages.openGate!.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();

        check(messages.openedRecipients).deepEquals(['keeper']);
        check(find.byType(PrivateThreadContent).evaluate()).length.equals(1);
        await tester.pump();
        await tester.pump();
        await tester.pump();
        check(messages.inboxRequests.isNotEmpty).isTrue();
        check(
          messages.readAcknowledgements,
        ).deepEquals(['keeper-conversation']);
        check(
          tester
              .widget<PrivateThreadContent>(find.byType(PrivateThreadContent))
              .sessionSlug,
        ).equals(slug);
        check(find.text('Close').evaluate()).isEmpty();
        check(router.state.uri.path).equals('/$slug');

        await ProviderScope.containerOf(
          tester.element(find.byType(PreJoinScreen)),
        ).read(messageSyncProvider.notifier).refresh();
        await tester.pump();
        check(
          messages.readAcknowledgements,
        ).deepEquals(['keeper-conversation', 'keeper-conversation']);

        unawaited(
          showDialog<void>(
            context: tester.element(find.byType(PreJoinScreen)),
            builder: (context) => AlertDialog(
              title: const Text('Unrelated dialog'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Dismiss unrelated'),
                ),
              ],
            ),
          ),
        );
        await tester.pump();
        check(
          messages.readAcknowledgements,
        ).deepEquals(['keeper-conversation', 'keeper-conversation']);
        check(find.text('Unrelated dialog').evaluate()).length.equals(1);
        check(router.state.uri.path).equals('/$slug');
        await tester.tap(find.text('Dismiss unrelated'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        check(find.byType(PrivateThreadContent).evaluate()).isEmpty();

        final acknowledgementsAfterDismissal =
            messages.readAcknowledgements.length;
        await ProviderScope.containerOf(
          tester.element(find.byType(PreJoinScreen)),
        ).read(messageSyncProvider.notifier).refresh();
        await tester.pump();
        check(
          messages.readAcknowledgements.length,
        ).equals(acknowledgementsAfterDismissal);

        authController.update(AuthState.unauthenticated());
        await tester.pumpAndSettle();
        check(find.text('Message Keeper').evaluate()).isEmpty();

        authController.update(AuthState.authenticated(user: _fakeUser));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        messages.failOpen = true;
        await tester.tap(find.text('Message Keeper'));
        await tester.pump();
        await tester.pump();
        check(
          find.text('Could not message Keeper').evaluate(),
        ).length.equals(1);
        check(find.byType(PrivateThreadContent).evaluate()).isEmpty();
        check(router.state.uri.path).equals('/$slug');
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
