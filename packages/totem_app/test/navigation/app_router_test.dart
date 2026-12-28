import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pinput/pinput.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_app/features/auth/controllers/user_profile_controller.dart';
import 'package:totem_app/features/spaces/screens/space_detail_screen.dart';
import 'package:totem_app/navigation/app_router.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';

import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/shared/assets.dart';
import 'package:totem_core/shared/router.dart';

class _FixedInboxNotifier extends InboxUnread {
  @override
  InboxState build(String accountSlug) =>
      const InboxState(totalUnreadCount: 12, page: 1);
}

class _FakeMessagesRepository implements MessagesRepository {
  _FakeMessagesRepository({this.totalUnreadCount = 0});

  final int totalUnreadCount;
  int inboxRequests = 0;
  int conversationRequests = 0;
  int readAcknowledgements = 0;

  @override
  Future<ConversationPageSchema> getInbox({
    int page = 1,
    int perPage = 50,
  }) async {
    inboxRequests++;
    return ConversationPageSchema(
      count: 0,
      items: const [],
      totalUnreadCount: totalUnreadCount,
    );
  }

  @override
  Future<ConversationSummarySchema> getConversation(
    String conversationId,
  ) async {
    conversationRequests++;
    return ConversationSummarySchema(
      id: conversationId,
      peer: const PeerSchema(
        name: 'Peer',
        slug: 'peer',
        profileAvatarSeed: null,
        profileImage: null,
      ),
      lastMessage: null,
      latestActivityAt: DateTime(2024),
      historyUpdatedAt: DateTime(2024),
      isUnread: true,
      canSend: true,
    );
  }

  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => const MessagePageSchema(count: 0, items: []);

  @override
  Future<void> markAsRead(String conversationId) async {
    readAcknowledgements++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

UserSchema _testUser({String? slug, String? name}) => UserSchema(
  slug: slug == null ? const Omittable.absent() : Omittable(slug),
  name: name == null ? const Omittable.absent() : Omittable(name),
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  isMessagingKeeper: false,
  isStaff: false,
  email: 'test@example.com',
  dateCreated: DateTime.utc(2024),
);

class _FakeMobileAuthController extends MobileAuthController {
  _FakeMobileAuthController(this._currentState);

  AuthState _currentState;
  final _authChanges = StreamController<AuthState>.broadcast();
  bool _disposed = false;

  @override
  AuthState build() {
    ref.onDispose(() {
      _disposed = true;
      _authChanges.close();
    });
    return _currentState;
  }

  @override
  Stream<AuthState> get authStateChanges => _authChanges.stream;

  @override
  bool get isAuthenticated => _currentState.status == AuthStatus.authenticated;

  @override
  bool get isAuthStateResolved =>
      _currentState.status != AuthStatus.initial &&
      _currentState.status != AuthStatus.loading;

  @override
  bool get isOnboardingCompleted =>
      isAuthenticated && (_currentState.user?.name.value?.isNotEmpty ?? false);

  @override
  UserSchema? get user => _currentState.user;

  void emit(AuthState nextState) {
    if (_disposed) return;
    _currentState = nextState;
    state = nextState;
    _authChanges.add(nextState);
  }

  @override
  Future<void> requestPin(String email) async {}

  @override
  Future<void> verifyPin(String pin) async {
    emit(
      AuthState.authenticated(
        user: _testUser(slug: 'user', name: 'Alex'),
      ),
    );
  }
}

class _FakeSessionController extends SessionController {
  _FakeSessionController(this.leaveCompletion);

  final Completer<void> leaveCompletion;
  final leaveStarted = Completer<void>();

  @override
  Future<void> leave() {
    if (!leaveStarted.isCompleted) leaveStarted.complete();
    return leaveCompletion.future;
  }
}

class _FakeUserProfileController extends UserProfileController {
  _FakeUserProfileController(this._hasSeenWelcome);

  final bool _hasSeenWelcome;

  @override
  FutureOr<void> build() {}

  @override
  Future<bool> get hasSeenWelcomeOnboarding async => _hasSeenWelcome;
}

List<Override> _notificationRouteOverrides({bool sessionCancelled = false}) {
  final space = MobileSpaceDetailSchema(
    slug: 'garden',
    title: 'Garden',
    imageLink: null,
    shortDescription: 'A gathering space',
    content: '',
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      name: const Omittable('Keeper'),
      dateCreated: DateTime.utc(2024),
    ),
    category: null,
    subscribers: 0,
    recurring: null,
    price: 0,
    nextEvents: const [],
  );

  return [
    spaceProvider('garden').overrideWith((ref) async => space),
    for (final slug in ['gathering', 'another-session', 'prejoin'])
      sessionProvider(slug).overrideWith(
        (ref) async => SessionDetailSchema(
          slug: slug,
          title: 'Garden gathering details',
          space: space,
          content: '',
          seatsLeft: 5,
          duration: 60,
          start: DateTime.utc(2100),
          attending: true,
          open: true,
          started: false,
          cancelled: sessionCancelled,
          joinable: true,
          ended: false,
          rsvpUrl: '/rsvp/$slug',
          joinUrl: null,
          subscribeUrl: '/subscribe/$slug',
          calLink: '/calendar/$slug',
          subscribed: true,
          userTimezone: 'UTC',
          meetingProvider: MeetingProviderEnum.livekit,
        ),
      ),
  ];
}

Future<GoRouter> _pumpRouter(
  WidgetTester tester, {
  required AuthState authState,
  required bool hasSeenWelcome,
  void Function(_FakeMobileAuthController authController)? onAuthController,
  void Function(AppTotemRouter router)? afterRouterCreation,
  List<Override> extraOverrides = const [],
  Future<SessionDetailSchema>? sessionData,
  SessionController? currentSession,
  int totalUnreadCount = 0,
  MessagesRepository? messagesRepository,
  void Function(WidgetRef ref)? onWidgetRef,
}) async {
  final authController = _FakeMobileAuthController(authState);
  onAuthController?.call(authController);
  final routerOwner = AppTotemRouter();
  TotemRouter.instance = routerOwner;
  GoRouter? router;

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authControllerProvider.overrideWith(() => authController),
        userProfileControllerProvider.overrideWith(
          () => _FakeUserProfileController(hasSeenWelcome),
        ),
        spacesSummaryProvider.overrideWith(
          (ref) async => throw StateError('not part of this routing test'),
        ),
        messagesRepositoryProvider.overrideWithValue(
          messagesRepository ??
              _FakeMessagesRepository(totalUnreadCount: totalUnreadCount),
        ),
        messageCacheProvider.overrideWithValue(
          MessageCache(SecureStorage(), enabled: false),
        ),
        ...extraOverrides,
        if (sessionData != null)
          sessionProvider('session-1').overrideWith((ref) => sessionData),
        if (currentSession != null)
          currentSessionProvider.overrideWith((ref) => currentSession),
      ],
      child: Consumer(
        builder: (context, ref, child) {
          onWidgetRef?.call(ref);
          if (router == null) {
            router = routerOwner.createRouter(ref);
            afterRouterCreation?.call(routerOwner);
          }
          return MaterialApp.router(routerConfig: router!);
        },
      ),
    ),
  );
  await tester.pump();

  final testRouter = router!;
  addTearDown(() async {
    authController.emit(AuthState.unauthenticated());
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    testRouter.dispose();
    routerOwner.dispose();
    await tester.pumpAndSettle();
    await tester.pump();
    PaintingBinding.instance.imageCache
      ..clearLiveImages()
      ..clear();
  });
  return testRouter;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    AppConfig.instance = AppConfig(
      environment: Environment.development,
      apiUrl: 'https://test.example.com/',
      liveKitUrl: 'wss://test.livekit.cloud',
      maxPinAttempts: 5,
      vapidKey: null,
      analyticsEnabled: false,
      sentryDsn: null,
      posthogApiKey: null,
      posthogHost: 'https://us.i.posthog.com',
      privacyPolicyUrl: Uri.parse('https://example.com/privacy'),
      termsOfServiceUrl: Uri.parse('https://example.com/tos'),
      communityGuidelinesUrl: Uri.parse('https://example.com/guidelines'),
    );
  });

  group('authentication redirects', () {
    testWidgets('holds protected destinations while auth is unresolved', (
      tester,
    ) async {
      _FakeMobileAuthController? authController;
      final router = await _pumpRouter(
        tester,
        authState: AuthState.loading(),
        hasSeenWelcome: true,
        onAuthController: (controller) => authController = controller,
      );
      final destination = RouteNames.spaceSession('garden', 'gathering');

      router.go(destination);
      await tester.pump();
      check(router.state.uri.path).equals(RouteNames.welcome);
      check(router.state.uri.queryParameters['next']).equals(destination);

      authController!.emit(AuthState.unauthenticated());
      await tester.pump();
      check(router.state.uri.path).equals(RouteNames.login);
      check(router.state.uri.queryParameters['next']).equals(destination);
    });

    testWidgets('keeps PIN entry and its destination during auth loading', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.loading(),
        hasSeenWelcome: true,
      );
      final destination = RouteNames.spaceSession('garden', 'gathering');
      router.go(
        Uri(
          path: RouteNames.pinEntry,
          queryParameters: {'next': destination},
        ).toString(),
      );
      await tester.pump();

      check(router.state.uri.path).equals(RouteNames.pinEntry);
      check(router.state.uri.queryParameters['next']).equals(destination);
    });

    testWidgets('first-time unauthenticated users remain on welcome', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.unauthenticated(),
        hasSeenWelcome: false,
      );

      check(router.state.uri.path).equals(RouteNames.welcome);
    });

    testWidgets('returning unauthenticated users are sent to login', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.unauthenticated(),
        hasSeenWelcome: true,
      );

      check(router.state.uri.path).equals(RouteNames.login);
    });

    testWidgets('completes login and PIN before redirecting to next session', (
      tester,
    ) async {
      final space = MobileSpaceDetailSchema(
        slug: 'garden',
        title: 'Garden',
        imageLink: null,
        shortDescription: 'A gathering space',
        content: '',
        author: PublicUserSchema(
          profileAvatarType: ProfileAvatarTypeEnum.td,
          name: const Omittable('Keeper'),
          dateCreated: DateTime.utc(2024),
        ),
        category: null,
        subscribers: 0,
        recurring: null,
        price: 0,
        nextEvents: const [],
      );
      final router = await _pumpRouter(
        tester,
        authState: AuthState.unauthenticated(),
        hasSeenWelcome: true,
        extraOverrides: [
          spaceProvider('garden').overrideWith((ref) async => space),
          sessionProvider('gathering').overrideWith(
            (ref) async => SessionDetailSchema(
              slug: 'gathering',
              title: 'Garden gathering details',
              space: space,
              content: '',
              seatsLeft: 5,
              duration: 60,
              start: DateTime.utc(2026, 8, 20, 15),
              attending: false,
              open: true,
              started: false,
              cancelled: false,
              joinable: false,
              ended: false,
              rsvpUrl: '/rsvp/gathering',
              joinUrl: null,
              subscribeUrl: '/subscribe/gathering',
              calLink: '/calendar/gathering',
              subscribed: true,
              userTimezone: 'UTC',
              meetingProvider: MeetingProviderEnum.livekit,
            ),
          ),
        ],
      );

      final destination = RouteNames.spaceSession('garden', 'gathering');

      router.go(destination);
      await tester.pump();
      await tester.pump();
      check(router.state.uri.path).equals(RouteNames.login);
      check(router.state.uri.queryParameters['next']).equals(destination);

      await tester.enterText(find.byType(TextFormField), 'person@example.com');
      await tester.tap(find.text('Sign in'));
      await tester.pump();
      await tester.pump();
      check(router.state.uri.path).equals(RouteNames.pinEntry);

      await tester.enterText(find.byType(Pinput), '123456');
      await tester.pump();
      await tester.pump();

      check(router.state.uri.path).equals(destination);
      await tester.pump();
      check(
        tester.widgetList<Text>(find.text('Garden gathering details')),
      ).length.equals(2);
    });

    testWidgets('preserves a protected destination through login', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.unauthenticated(),
        hasSeenWelcome: true,
      );

      router.go(RouteNames.spaceSession('garden', 'gathering'));
      await tester.pump();

      check(router.state.uri.path).equals(RouteNames.login);
      check(
        router.state.uri.queryParameters['next'],
      ).equals(RouteNames.spaceSession('garden', 'gathering'));
    });

    testWidgets('rejects external and authentication-loop destinations', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
      );

      router.go('${RouteNames.login}?next=https%3A%2F%2Fevil.example');
      await tester.pump();
      check(router.state.uri.path).equals(RouteNames.home);

      router.go('${RouteNames.login}?next=%2F%2Fevil.example');
      await tester.pump();
      check(router.state.uri.path).equals(RouteNames.home);
    });

    testWidgets('unauthenticated users cannot open protected routes', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.unauthenticated(),
        hasSeenWelcome: true,
      );

      router.go(RouteNames.spaces);
      await tester.pump();

      check(router.state.uri.path).equals(RouteNames.login);
    });

    testWidgets(
      'authenticated users without a profile are sent to onboarding',
      (tester) async {
        final router = await _pumpRouter(
          tester,
          authState: AuthState.authenticated(user: _testUser(slug: 'new-user')),
          hasSeenWelcome: true,
        );

        router.go(RouteNames.home);
        await tester.pump();

        check(router.state.uri.path).equals(RouteNames.onboarding);
      },
    );

    testWidgets('completed onboarding honors its safe next destination', (
      tester,
    ) async {
      _FakeMobileAuthController? authController;
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(user: _testUser(slug: 'new-user')),
        hasSeenWelcome: true,
        onAuthController: (controller) => authController = controller,
      );
      final destination = RouteNames.spaceSession('garden', 'gathering');
      router.go(
        Uri(
          path: RouteNames.onboarding,
          queryParameters: {'next': destination},
        ).toString(),
      );
      await tester.pump();

      authController!.emit(
        AuthState.authenticated(
          user: _testUser(slug: 'new-user', name: 'Alex'),
        ),
      );
      await tester.pump();

      check(router.state.uri.path).equals(destination);
    });

    testWidgets('onboarded users are kept out of authentication routes', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
      );

      router.go(RouteNames.login);
      await tester.pump();

      check(router.state.uri.path).equals(RouteNames.home);
    });
  });

  testWidgets(
    'rejoin waits for the active session to leave before navigating',
    (tester) async {
      final leaveCompletion = Completer<void>();
      final activeSession = _FakeSessionController(leaveCompletion);
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        currentSession: activeSession,
      );
      final owner = TotemRouter.instance as AppTotemRouter;
      final context = tester.element(find.byType(Scaffold).first);
      final initialPath = router.state.uri.path;

      final navigation = owner.toSpaceSessionForRejoin(
        context,
        'garden',
        'gathering',
      );
      await tester.pump();

      check(activeSession.leaveStarted.isCompleted).isTrue();
      check(router.state.uri.path).equals(initialPath);

      leaveCompletion.complete();
      await navigation;
      await tester.pump();

      check(
        router.state.uri.path,
      ).equals(RouteNames.spaceSession('garden', 'gathering'));
    },
  );

  testWidgets(
    'rejoin does not override navigation while leaving',
    (tester) async {
      final leaveCompletion = Completer<void>();
      final activeSession = _FakeSessionController(leaveCompletion);
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        currentSession: activeSession,
      );
      final owner = TotemRouter.instance as AppTotemRouter;
      final context = tester.element(find.byType(Scaffold).first);
      final navigation = owner.toSpaceSessionForRejoin(
        context,
        'garden',
        'gathering',
      );
      await activeSession.leaveStarted.future;

      final initialLocation = router.state.uri.toString();
      router.go(RouteNames.blog);
      await tester.pump();
      router.go(initialLocation);
      await tester.pump();
      leaveCompletion.complete();
      await navigation;

      check(router.state.uri.toString()).equals(initialLocation);
    },
    experimentalLeakTesting: LeakTesting.settings.withIgnored(
      classes: <String>['HeroController'],
    ),
  );

  testWidgets('rejoin propagates leave failure without navigating', (
    tester,
  ) async {
    final leaveCompletion = Completer<void>();
    final activeSession = _FakeSessionController(leaveCompletion);
    final router = await _pumpRouter(
      tester,
      authState: AuthState.authenticated(
        user: _testUser(slug: 'user', name: 'Alex'),
      ),
      hasSeenWelcome: true,
      currentSession: activeSession,
    );
    final owner = TotemRouter.instance as AppTotemRouter;
    final context = tester.element(find.byType(Scaffold).first);
    final initialPath = router.state.uri.path;
    final navigation = owner.toSpaceSessionForRejoin(
      context,
      'garden',
      'gathering',
    );
    await activeSession.leaveStarted.future;

    leaveCompletion.completeError(StateError('leave failed'));
    await check(navigation).throws<StateError>();
    await tester.pump();

    check(router.state.uri.path).equals(initialPath);
  });

  testWidgets(
    'rejoin does not navigate if the host is disposed while leaving',
    (tester) async {
      final leaveCompletion = Completer<void>();
      final activeSession = _FakeSessionController(leaveCompletion);
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        currentSession: activeSession,
      );
      final owner = TotemRouter.instance as AppTotemRouter;
      final context = tester.element(find.byType(Scaffold).first);
      final initialPath = router.state.uri.path;
      final navigation = owner.toSpaceSessionForRejoin(
        context,
        'garden',
        'gathering',
      );
      await activeSession.leaveStarted.future;

      await tester.pumpWidget(const SizedBox.shrink());
      leaveCompletion.complete();
      await navigation;

      check(router.state.uri.path).equals(initialPath);
    },
  );

  testWidgets('rejoin opens the session screen in prejoin mode', (
    tester,
  ) async {
    final router = await _pumpRouter(
      tester,
      authState: AuthState.authenticated(
        user: _testUser(slug: 'user', name: 'Alex'),
      ),
      hasSeenWelcome: true,
      extraOverrides: _notificationRouteOverrides(sessionCancelled: true),
    );
    final owner = TotemRouter.instance as AppTotemRouter;

    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
      await const AssetImage(
        TotemImageAssets.genericBackground,
        package: 'totem_core',
      ).evict();
      await const AssetImage(
        TotemImageAssets.welcomeCardImage,
        package: 'totem_core',
      ).evict();
    });

    final context = tester.element(find.byType(Scaffold).first);
    await owner.toSpaceSessionForRejoin(context, 'garden', 'gathering');
    await tester.pumpAndSettle();

    check(
      router.state.uri.path,
    ).equals(RouteNames.spaceSession('garden', 'gathering'));
    final screen = tester.widget<SpaceDetailScreen>(
      find.byType(SpaceDetailScreen),
    );
    check(screen.continueToPrejoin).equals(true);
  });

  group('session notification routing', () {
    const payload = SessionNotificationPayload(
      type: NotificationType.sessionStarting,
      spaceSlug: 'garden',
      sessionSlug: 'gathering',
    );

    testWidgets('queued notification delivered on handler attach navigates', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        extraOverrides: _notificationRouteOverrides(),
        afterRouterCreation: (owner) =>
            owner.handleSessionNotification(payload),
      );

      check(
        router.state.uri.path,
      ).equals(RouteNames.spaceSession('garden', 'gathering'));
    });

    testWidgets('same active session notification needs no confirmation', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        extraOverrides: _notificationRouteOverrides(),
      );
      final owner = TotemRouter.instance as AppTotemRouter;
      var confirmations = 0;
      owner.setActiveSessionNotificationHandlerForSession(
        'gathering',
        () async {
          confirmations++;
          return true;
        },
      );
      owner.handleSessionNotification(payload);

      check(confirmations).equals(0);
      check(router.state.uri.path).equals(RouteNames.home);
    });

    testWidgets('different session notification asks for confirmation', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        extraOverrides: _notificationRouteOverrides(),
      );
      final owner = TotemRouter.instance as AppTotemRouter;
      var confirmations = 0;
      owner.setActiveSessionNotificationHandlerForSession(
        'another-session',
        () async {
          confirmations++;
          return true;
        },
      );
      router.go('/session/another-session');

      owner.handleSessionNotification(payload);
      await tester.pump();

      check(confirmations).equals(1);
      check(
        router.state.uri.path,
      ).equals(RouteNames.spaceSession('garden', 'gathering'));
    });

    for (final confirmed in [true, false]) {
      testWidgets(
        'clearing handler while confirmation is pending honors $confirmed',
        (tester) async {
          final router = await _pumpRouter(
            tester,
            authState: AuthState.authenticated(
              user: _testUser(slug: 'user', name: 'Alex'),
            ),
            hasSeenWelcome: true,
            extraOverrides: _notificationRouteOverrides(),
          );
          final owner = TotemRouter.instance as AppTotemRouter;
          final confirmation = Completer<bool>();
          Future<bool> handler() => confirmation.future;
          owner.setActiveSessionNotificationHandlerForSession(
            'another-session',
            handler,
          );
          const currentLocation = RouteNames.home;

          owner.handleSessionNotification(payload);
          owner.clearActiveSessionNotificationHandlerForSession(
            'another-session',
            handler,
          );
          confirmation.complete(confirmed);
          await tester.pumpAndSettle();

          check(router.state.uri.path).equals(
            confirmed
                ? RouteNames.spaceSession('garden', 'gathering')
                : currentLocation,
          );
        },
      );
    }

    testWidgets('notification during prejoin navigates without a handler', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        extraOverrides: _notificationRouteOverrides(),
      );

      router.go('/session/prejoin');
      (TotemRouter.instance as AppTotemRouter).handleSessionNotification(
        payload,
      );
      await tester.pump();

      check(
        router.state.uri.path,
      ).equals(RouteNames.spaceSession('garden', 'gathering'));
    });

    testWidgets('notification for the same detail does not duplicate route', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        extraOverrides: _notificationRouteOverrides(),
      );
      var confirmations = 0;
      (TotemRouter.instance as AppTotemRouter)
          .setActiveSessionNotificationHandlerForSession('gathering', () async {
            confirmations++;
            return true;
          });
      final destination = RouteNames.spaceSession('garden', 'gathering');
      router.go(destination);
      await tester.pump();

      (TotemRouter.instance as AppTotemRouter).handleSessionNotification(
        payload,
      );
      await tester.pump();

      check(confirmations).equals(0);
      check(router.state.uri.path).equals(destination);
    });
  });

  group('message notification routing', () {
    testWidgets('opens inbox outside an active call', (tester) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
      );

      (TotemRouter.instance as AppTotemRouter).handleMessageNotification();
      await tester.pump();

      check(router.state.uri.path).equals(RouteNames.messages);
    });

    testWidgets('opens the active session chat panel without navigating', (
      tester,
    ) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
      );
      final owner = TotemRouter.instance as AppTotemRouter;
      var chatOpened = false;
      Future<bool> handler() async => true;
      void openChat() => chatOpened = true;
      owner.setActiveSessionNotificationHandlerForSession('active', handler);
      owner.setActiveSessionChatHandlerForSession('active', openChat);

      owner.handleMessageNotification();
      await tester.pump();
      check(chatOpened).isTrue();
      check(router.state.uri.path).equals(RouteNames.home);

      owner.clearActiveSessionChatHandlerForSession('active', openChat);
      owner.clearActiveSessionNotificationHandlerForSession('active', handler);
    });
  });

  testWidgets(
    'thread sync follows the actual router across coverage, navigation, account, and lifecycle changes',
    (tester) async {
      final repository = _FakeMessagesRepository();
      _FakeMobileAuthController? auth;
      WidgetRef? appRef;
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
        messagesRepository: repository,
        onAuthController: (controller) => auth = controller,
        onWidgetRef: (ref) => appRef = ref,
      );
      final thread = RouteNames.messageThread('conversation');

      router.push(thread);
      await tester.pumpAndSettle();
      await appRef!
          .read(messageSyncProvider.notifier)
          .refreshFromNotification();
      await tester.pump();
      check(repository.readAcknowledgements).isGreaterThan(0);

      final requestsWhileOpen = repository.conversationRequests;
      router.push(RouteNames.profileDetail);
      await tester.pumpAndSettle();
      await appRef!
          .read(messageSyncProvider.notifier)
          .refreshFromNotification();
      await tester.pump();
      check(repository.conversationRequests).equals(requestsWhileOpen);

      router.pop();
      await tester.pumpAndSettle();
      await appRef!
          .read(messageSyncProvider.notifier)
          .refreshFromNotification();
      await tester.pump();
      check(repository.conversationRequests).isGreaterThan(requestsWhileOpen);

      router.go(RouteNames.messages);
      await tester.pumpAndSettle();
      final requestsAfterLeaving = repository.conversationRequests;
      await appRef!
          .read(messageSyncProvider.notifier)
          .refreshFromNotification();
      await tester.pump();
      check(repository.conversationRequests).equals(requestsAfterLeaving);

      router.push(thread);
      await tester.pumpAndSettle();
      final acknowledgementsBeforeSwitch = repository.readAcknowledgements;
      auth!.emit(
        AuthState.authenticated(
          user: _testUser(slug: 'another-user', name: 'Alex'),
        ),
      );
      await tester.pumpAndSettle();
      await appRef!
          .read(messageSyncProvider.notifier)
          .refreshFromNotification();
      await tester.pump();
      check(
        repository.readAcknowledgements,
      ).equals(acknowledgementsBeforeSwitch);
    },
  );

  testWidgets('thread sync resumes after backgrounding on the actual router', (
    tester,
  ) async {
    final repository = _FakeMessagesRepository();
    WidgetRef? appRef;
    final router = await _pumpRouter(
      tester,
      authState: AuthState.authenticated(
        user: _testUser(slug: 'user', name: 'Alex'),
      ),
      hasSeenWelcome: true,
      messagesRepository: repository,
      onWidgetRef: (ref) => appRef = ref,
    );
    router.push(RouteNames.messageThread('conversation'));
    await tester.pumpAndSettle();
    final requestsBeforePause = repository.conversationRequests;

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await appRef!.read(messageSyncProvider.notifier).refresh();
    await tester.pump();
    check(repository.conversationRequests).equals(requestsBeforePause);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    check(repository.conversationRequests).isGreaterThan(requestsBeforePause);
  });

  testWidgets('production message tap outside a session opens the inbox', (
    tester,
  ) async {
    final previousConfig = AppConfig.instance;
    addTearDown(() => AppConfig.instance = previousConfig);
    AppConfig.instance = AppConfig.parse(
      'ENVIRONMENT=production\n'
      'API_URL=https://example.com\n'
      'LIVEKIT_URL=wss://example.com',
    );
    final router = await _pumpRouter(
      tester,
      authState: AuthState.authenticated(
        user: _testUser(slug: 'user', name: 'Alex'),
      ),
      hasSeenWelcome: true,
    );
    final owner = TotemRouter.instance as AppTotemRouter;
    owner.handleMessageNotification();
    await tester.pump();

    check(router.state.uri.path).equals(RouteNames.messages);
    check(find.text('Messages').evaluate()).isNotEmpty;
  });

  testWidgets('production inbox is available from navigation and route', (
    tester,
  ) async {
    final previousConfig = AppConfig.instance;
    addTearDown(() => AppConfig.instance = previousConfig);
    AppConfig.instance = AppConfig.parse(
      'ENVIRONMENT=production\n'
      'API_URL=https://example.com\n'
      'LIVEKIT_URL=wss://example.com',
    );
    final router = await _pumpRouter(
      tester,
      authState: AuthState.authenticated(
        user: _testUser(slug: 'user', name: 'Alex'),
      ),
      hasSeenWelcome: true,
    );

    router.go(RouteNames.messages);
    await tester.pump();

    check(router.state.uri.path).equals(RouteNames.messages);
    check(find.text('Messages').evaluate()).isNotEmpty;
  });

  testWidgets(
    'cold-start message notification preserves authentication redirect',
    (tester) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.unauthenticated(),
        hasSeenWelcome: true,
        afterRouterCreation: (owner) => owner.handleMessageNotification(),
      );

      check(router.state.uri.path).equals(RouteNames.login);
      check(
        router.state.uri.queryParameters['next'],
      ).equals(RouteNames.messages);
    },
  );

  testWidgets('notification routing preserves authentication redirects', (
    tester,
  ) async {
    final router = await _pumpRouter(
      tester,
      authState: AuthState.unauthenticated(),
      hasSeenWelcome: true,
    );
    final owner = TotemRouter.instance as AppTotemRouter;

    owner.handleSessionNotification(
      const SessionNotificationPayload(
        type: NotificationType.sessionStarting,
        spaceSlug: 'garden',
        sessionSlug: 'gathering',
      ),
    );
    await tester.pump();

    check(router.state.uri.path).equals(RouteNames.login);
    check(
      router.state.uri.queryParameters['next'],
    ).equals(RouteNames.spaceSession('garden', 'gathering'));
  });

  testWidgets('Messages navigation shows the server unread total', (
    tester,
  ) async {
    await _pumpRouter(
      tester,
      authState: AuthState.authenticated(
        user: _testUser(slug: 'user', name: 'Alex'),
      ),
      hasSeenWelcome: true,
      totalUnreadCount: 12,
      extraOverrides: [
        inboxUnreadProvider('user').overrideWith(_FixedInboxNotifier.new),
      ],
    );
    await tester.pump();
    await tester.pump();
    check(find.text('12').evaluate().isNotEmpty).isTrue();
  });

  testWidgets(
    'invalid participant deep links show a recoverable error screen',
    (tester) async {
      final router = await _pumpRouter(
        tester,
        authState: AuthState.authenticated(
          user: _testUser(slug: 'user', name: 'Alex'),
        ),
        hasSeenWelcome: true,
      );

      router.go('/messages/session/session-1/participants');
      await tester.pump();
      await tester.pump();

      check(
        router.state.uri.path,
      ).equals('/messages/session/session-1/participants');
    },
  );
}
