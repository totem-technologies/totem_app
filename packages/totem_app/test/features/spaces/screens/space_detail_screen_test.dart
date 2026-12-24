import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:checks/checks.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_app/features/spaces/screens/space_detail_screen.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/assets.dart';

import 'package:totem_core/shared/totem_icons.dart';

import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/widgets/confetti.dart';

import '../../../../../totem_core/test/setup.dart';
import '../../auth/controllers/auth_test_support.dart';

Finder _totemIcon(String icon) => find.byWidgetPredicate(
  (widget) => widget is TotemIcon && widget.icon == icon,
);

final class _FakeAuthController extends AuthController {
  _FakeAuthController({this.testUser});

  final UserSchema? testUser;

  @override
  AuthState build() => testUser == null
      ? const AuthState(status: AuthStatus.unauthenticated)
      : AuthState.authenticated(user: testUser!);

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  bool get isAuthenticated => false;

  @override
  Future<void> logout() async {}

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  UserSchema? get user => testUser;
}

MobileSpaceDetailSchema _space(
  String slug,
  String title, {
  List<NextSessionSchema> nextEvents = const [],
}) {
  return MobileSpaceDetailSchema(
    slug: slug,
    title: title,
    imageLink: null,
    shortDescription: 'A test space',
    content: '',
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      name: Omittable('Test Keeper'),
      slug: Omittable('test-keeper'),
      dateCreated: DateTime.utc(2026),
    ),
    category: null,
    subscribers: 1,
    recurring: null,
    price: 0,
    nextEvents: nextEvents,
  );
}

SessionDetailSchema _session({
  required String slug,
  required String title,
  required MobileSpaceDetailSchema space,
  required bool attending,
  DateTime? start,
  bool joinable = false,
  bool ended = false,
  bool canMessageKeeper = false,
  MeetingProviderEnum meetingProvider = MeetingProviderEnum.livekit,
}) {
  return SessionDetailSchema(
    slug: slug,
    title: title,
    space: space,
    content: '',
    seatsLeft: 5,
    duration: 60,
    start: start ?? DateTime.now().add(const Duration(days: 7)),
    attending: attending,
    open: true,
    started: false,
    cancelled: false,
    joinable: joinable,
    ended: ended,
    rsvpUrl: '/rsvp/$slug',
    joinUrl: null,
    subscribeUrl: '/subscribe/$slug',
    calLink: '/calendar/$slug',
    subscribed: true,
    userTimezone: 'UTC',
    meetingProvider: meetingProvider,
    canMessageKeeper: canMessageKeeper,
  );
}

const _emptySummary = SummarySpacesSchema(
  upcoming: [],
  forYou: [],
  explore: [],
);

void main() {
  testWidgets('presents the session time in the local timezone', (
    tester,
  ) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
    });

    final start = DateTime(2098, 12, 31, 20).toUtc();
    final space = _space('local-time-space', 'Local Time Space');
    final session = _session(
      slug: 'local-time-session',
      title: 'Local Time Session',
      space: space,
      attending: true,
      start: start,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuthController.new),
          spaceProvider(space.slug).overrideWith((_) async => space),
          sessionProvider(session.slug).overrideWith((_) async => session),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: SpaceDetailScreen(slug: space.slug, sessionSlug: session.slug),
        ),
      ),
    );
    await tester.pumpAndSettle();

    check(tester.widgetList(find.text('Wednesday, Dec 31'))).length.equals(1);
    check(
      tester.widgetList(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              widget.data?.replaceAll('\u202f', ' ') ==
                  '8:00 PM ${start.toLocal().timeZoneName}',
        ),
      ),
    ).length.equals(1);
  });
  setUpAll(() {
    setupAppConfig();
    silenceLogger();
    TotemRouter.instance = FakeTotemRouter();
  });

  Future<GoRouter> pumpRejoinFlow(
    WidgetTester tester,
    MobileSpaceDetailSchema space,
    SessionDetailSchema session, {
    ProviderContainer? container,
  }) async {
    final router = GoRouter(
      initialLocation: '/spaces/${space.slug}/session/${session.slug}',
      routes: [
        GoRoute(
          path: '/spaces/:spaceSlug/session/:sessionSlug',
          builder: (context, state) => SpaceDetailScreen(
            slug: state.pathParameters['spaceSlug']!,
            sessionSlug: state.pathParameters['sessionSlug'],
            continueToPrejoin: true,
          ),
        ),
        GoRoute(
          path: '/session/:slug',
          builder: (context, state) =>
              Scaffold(body: Text('Prejoin ${state.pathParameters['slug']}')),
        ),
        GoRoute(
          path: '/other',
          builder: (context, state) =>
              const Scaffold(body: Text('Other route')),
        ),
      ],
    );
    final app = MaterialApp.router(
      theme: AppTheme.lightTheme,
      routerConfig: router,
    );
    await tester.pumpWidget(
      container == null
          ? ProviderScope(
              overrides: [
                authControllerProvider.overrideWith(_FakeAuthController.new),
                spaceProvider(space.slug).overrideWith((_) async => space),
                sessionProvider(
                  session.slug,
                ).overrideWith((_) async => session),
              ],
              child: app,
            )
          : UncontrolledProviderScope(container: container, child: app),
    );
    return router;
  }

  testWidgets('shows Message Keeper only when the server allows it', (
    tester,
  ) async {
    setupAppConfig(environment: Environment.production);
    addTearDown(() => setupAppConfig());
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
    });

    final space = _space('keeper-message-space', 'Keeper Message Space');
    final session = _session(
      slug: 'keeper-message-session',
      title: 'Keeper Message Session',
      space: space,
      attending: true,
      canMessageKeeper: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuthController.new),
          spaceProvider(space.slug).overrideWith((_) async => space),
          sessionProvider(session.slug).overrideWith((_) async => session),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: SpaceDetailScreen(slug: space.slug, sessionSlug: session.slug),
        ),
      ),
    );
    await tester.pumpAndSettle();

    check(find.text('Message Keeper').evaluate()).length.equals(1);
  });

  testWidgets('does not offer the keeper a conversation with themselves', (
    tester,
  ) async {
    final space = _space('keeper-message-space', 'Keeper Message Space');
    final session = _session(
      slug: 'keeper-message-session',
      title: 'Keeper Message Session',
      space: space,
      attending: true,
      canMessageKeeper: true,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FakeAuthController(
              testUser: testUserSchema(slug: 'test-keeper'),
            ),
          ),
          spaceProvider(space.slug).overrideWith((_) async => space),
          sessionProvider(session.slug).overrideWith((_) async => session),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: SpaceDetailScreen(slug: space.slug, sessionSlug: session.slug),
        ),
      ),
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
    });
    await tester.pumpAndSettle();

    check(find.text('Message Keeper').evaluate()).isEmpty();
  });

  testWidgets(
    'rejoin continues through the join action for an eligible session',
    (tester) async {
      final space = _space('rejoin-space', 'Rejoin Space');
      final session = _session(
        slug: 'rejoin-session',
        title: 'Rejoin Session',
        space: space,
        attending: true,
        start: DateTime.now().subtract(const Duration(minutes: 1)),
        joinable: true,
      );
      final router = await pumpRejoinFlow(tester, space, session);
      addTearDown(router.dispose);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        tester.binding.imageCache.clearLiveImages();
        tester.binding.imageCache.clear();
      });

      await tester.pumpAndSettle();

      check(find.text('Prejoin ${session.slug}').evaluate()).isNotEmpty();
    },
  );

  testWidgets('rejoin does not continue when the session is not joinable', (
    tester,
  ) async {
    final space = _space('rejoin-space', 'Rejoin Space');
    final session = _session(
      slug: 'rejoin-session',
      title: 'Rejoin Session',
      space: space,
      attending: true,
      start: DateTime.now().subtract(const Duration(minutes: 1)),
    );
    final router = await pumpRejoinFlow(tester, space, session);
    addTearDown(router.dispose);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
    });

    await tester.pumpAndSettle();

    check(find.text('Prejoin ${session.slug}').evaluate()).isEmpty();
    final message = tester.widget<Semantics>(
      find.byKey(const ValueKey('rejoin-ineligible-message')),
    );
    check(message.properties.label).equals(
      'Session is not available to join. Check the session details for your available options.',
    );
    check(message.properties.liveRegion).equals(true);
  });

  testWidgets(
    'rejoin clears unavailable message after session becomes joinable without retrying',
    (tester) async {
      final space = _space('rejoin-space', 'Rejoin Space');
      var currentSession = _session(
        slug: 'rejoin-session',
        title: 'Rejoin Session',
        space: space,
        attending: true,
        start: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_FakeAuthController.new),
          spaceProvider(space.slug).overrideWith((_) async => space),
          sessionProvider(
            currentSession.slug,
          ).overrideWith((_) async => currentSession),
        ],
      );
      addTearDown(container.dispose);
      final router = await pumpRejoinFlow(
        tester,
        space,
        currentSession,
        container: container,
      );
      addTearDown(router.dispose);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        tester.binding.imageCache.clearLiveImages();
        tester.binding.imageCache.clear();
      });

      await tester.pumpAndSettle();
      check(find.text('Prejoin ${currentSession.slug}').evaluate()).isEmpty();
      final unavailableMessage = find.byKey(
        const ValueKey('rejoin-ineligible-message'),
      );
      check(unavailableMessage.evaluate()).length.equals(1);

      container.invalidate(sessionProvider(currentSession.slug));
      await tester.pumpAndSettle();
      check(unavailableMessage.evaluate()).length.equals(1);

      currentSession = _session(
        slug: 'rejoin-session',
        title: 'Refreshed but still unavailable',
        space: space,
        attending: true,
        start: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      container.invalidate(sessionProvider(currentSession.slug));
      await tester.pumpAndSettle();
      check(unavailableMessage.evaluate()).length.equals(1);

      currentSession = _session(
        slug: 'rejoin-session',
        title: 'Rejoin Session',
        space: space,
        attending: true,
        start: DateTime.now().subtract(const Duration(minutes: 1)),
        joinable: true,
      );
      container.invalidate(sessionProvider(currentSession.slug));
      await tester.pumpAndSettle();

      check(find.text('Prejoin ${currentSession.slug}').evaluate()).isEmpty();
      check(find.text('Rejoin Space').evaluate()).isNotEmpty();
      check(unavailableMessage.evaluate()).isEmpty();
    },
  );

  testWidgets('rejoin stays on another route after session refresh', (
    tester,
  ) async {
    final space = _space('rejoin-space', 'Rejoin Space');
    var currentSession = _session(
      slug: 'rejoin-session',
      title: 'Rejoin Session',
      space: space,
      attending: true,
      start: DateTime.now().subtract(const Duration(minutes: 1)),
    );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        spaceProvider(space.slug).overrideWith((_) async => space),
        sessionProvider(
          currentSession.slug,
        ).overrideWith((_) async => currentSession),
      ],
    );
    addTearDown(container.dispose);
    final router = await pumpRejoinFlow(
      tester,
      space,
      currentSession,
      container: container,
    );
    addTearDown(router.dispose);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
    });

    await tester.pumpAndSettle();
    router.push<void>('/other');
    await tester.pumpAndSettle();

    currentSession = _session(
      slug: 'rejoin-session',
      title: 'Rejoin Session',
      space: space,
      attending: true,
      start: DateTime.now().subtract(const Duration(minutes: 1)),
      joinable: true,
    );
    container.invalidate(sessionProvider(currentSession.slug));
    await tester.pumpAndSettle();

    check(find.text('Other route').evaluate()).length.equals(1);
    check(find.text('Prejoin ${currentSession.slug}').evaluate()).isEmpty();
  });

  testWidgets('rejoin does not bypass a non-LiveKit meeting provider', (
    tester,
  ) async {
    final space = _space('rejoin-space', 'Rejoin Space');
    final session = _session(
      slug: 'rejoin-session',
      title: 'Rejoin Session',
      space: space,
      attending: true,
      start: DateTime.now().subtract(const Duration(minutes: 1)),
      joinable: true,
      meetingProvider: MeetingProviderEnum.googleMeet,
    );
    final router = await pumpRejoinFlow(tester, space, session);
    addTearDown(router.dispose);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
    });

    await tester.pumpAndSettle();

    check(find.text('Prejoin ${session.slug}').evaluate()).isEmpty();
  });

  testWidgets(
    'shows the conflict dialog when RSVP overlaps a session',
    (tester) async {
      addTearDown(() async {
        ConfettiController.clear();
        final dialog = find.byType(Dialog);
        if (dialog.evaluate().isNotEmpty) {
          Navigator.of(tester.element(dialog)).pop();
          await tester.pumpAndSettle();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pump(const Duration(seconds: 1));
        tester.binding.imageCache.clearLiveImages();
        tester.binding.imageCache.clear();
      });

      final newSpace = _space('new-space', 'New Space');
      final existingSpace = _space('existing-space', 'Existing Space');
      final newSession = _session(
        slug: 'new-session',
        title: 'New session',
        space: newSpace,
        attending: false,
      );
      final existingSession = _session(
        slug: 'existing-session',
        title: 'Existing session',
        space: existingSpace,
        attending: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_FakeAuthController.new),
            spaceProvider(newSpace.slug).overrideWith((_) async => newSpace),
            sessionProvider(
              newSession.slug,
            ).overrideWith((_) async => newSession),
            rsvpConfirmProvider(newSession.slug).overrideWith(
              (_) async => throw RsvpConflictException(
                SessionConflictSchema(
                  message: 'Conflict',
                  conflictingSessions: [existingSession],
                ),
              ),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.lightTheme,
            home: SpaceDetailScreen(
              slug: newSpace.slug,
              sessionSlug: newSession.slug,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Attend'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      check(
        tester.widgetList(find.text('You have a session at this time.')),
      ).length.equals(1);
      check(tester.widgetList(find.text('Existing session'))).length.equals(1);
      check(
        tester.widgetList(find.text('New session')),
      ).length.isGreaterOrEqual(1);
      check(tester.widgetList(find.text('Switch sessions'))).length.equals(1);
    },
    experimentalLeakTesting: LeakTesting.settings.withIgnored(
      classes: <String>['ImageStreamCompleterHandle'],
    ),
  );

  testWidgets('invalidates the spaces summary after a successful RSVP', (
    tester,
  ) async {
    addTearDown(() async {
      ConfettiController.clear();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 1));
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
    });

    var summaryLoads = 0;
    final space = _space('new-space', 'New Space');
    final session = _session(
      slug: 'new-session',
      title: 'New session',
      space: space,
      attending: false,
    );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        spaceProvider(space.slug).overrideWith((_) async => space),
        sessionProvider(session.slug).overrideWith((_) async => session),
        rsvpConfirmProvider(session.slug).overrideWith((_) async => true),
        spacesSummaryProvider.overrideWith((_) async {
          summaryLoads++;
          return _emptySummary;
        }),
      ],
    );
    addTearDown(container.dispose);

    await container.read(spacesSummaryProvider.future);
    check(summaryLoads).equals(1);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: SpaceDetailScreen(slug: space.slug, sessionSlug: session.slug),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Attend'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    check(tester.widgetList(find.text("You're going!"))).length.equals(1);

    await tester.tap(_totemIcon(TotemIcons.close));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await container.read(spacesSummaryProvider.future);

    check(summaryLoads).equals(2);
    ConfettiController.clear();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    tester.binding.imageCache.clearLiveImages();
    tester.binding.imageCache.clear();
  });

  testWidgets('refreshes the current state after returning from a session', (
    tester,
  ) async {
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await const AssetImage(
        TotemImageAssets.genericBackground,
        package: 'totem_core',
      ).evict();
      tester.binding.imageCache.clearLiveImages();
      tester.binding.imageCache.clear();
    });

    var spaceLoads = 0;
    var eventLoads = 0;
    var summaryLoads = 0;
    final upcomingSession = NextSessionSchema(
      slug: 'upcoming-session',
      start: DateTime.now().add(const Duration(days: 14)),
      link: '/sessions/upcoming-session',
      title: 'Upcoming session',
      seatsLeft: 4,
      duration: 60,
      meetingProvider: MeetingProviderEnum.livekit,
      calLink: '/calendar/upcoming-session',
      attending: false,
      cancelled: false,
      open: true,
      joinable: false,
    );
    final space = _space(
      'new-space',
      'New Space',
      nextEvents: [upcomingSession],
    );
    final currentSession = _session(
      slug: 'current-session',
      title: 'Current session',
      space: space,
      attending: true,
    );
    final refreshedCurrentSession = _session(
      slug: 'current-session',
      title: 'Current session',
      space: space,
      attending: false,
    );
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_FakeAuthController.new),
        spaceProvider(space.slug).overrideWith((_) async {
          spaceLoads++;
          return space;
        }),
        sessionProvider(currentSession.slug).overrideWith((_) async {
          eventLoads++;
          return eventLoads == 1 ? currentSession : refreshedCurrentSession;
        }),
        spacesSummaryProvider.overrideWith((_) async {
          summaryLoads++;
          return _emptySummary;
        }),
      ],
    );
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => SpaceDetailScreen(
            slug: space.slug,
            sessionSlug: currentSession.slug,
          ),
        ),
        GoRoute(
          path: '/spaces/:spaceSlug/session/:eventSlug',
          builder: (_, _) => const Scaffold(body: Text('Other session')),
        ),
      ],
    );
    addTearDown(router.dispose);

    await container.read(spacesSummaryProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          theme: AppTheme.lightTheme,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    check((spaceLoads, eventLoads, summaryLoads)).equals((1, 1, 1));
    check(
      tester.widgetList(find.byTooltip('Give up your spot')),
    ).length.equals(1);

    await tester.scrollUntilVisible(
      find.text('Upcoming session'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Upcoming session'));
    await tester.pumpAndSettle();
    check(tester.widgetList(find.text('Other session'))).length.equals(1);

    router.pop();
    await tester.pumpAndSettle();
    await container.read(spacesSummaryProvider.future);

    check((spaceLoads, eventLoads, summaryLoads)).equals((2, 2, 2));
    check(tester.widgetList(find.text('Attend'))).length.equals(1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await const AssetImage(
      TotemImageAssets.genericBackground,
      package: 'totem_core',
    ).evict();
    tester.binding.imageCache.clearLiveImages();
    tester.binding.imageCache.clear();
  });
}
