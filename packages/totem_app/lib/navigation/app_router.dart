import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' as foundation;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:posthog_flutter/posthog_flutter.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_app/features/auth/controllers/user_profile_controller.dart';
import 'package:totem_app/widgets/offline_indicator.dart';
import 'package:totem_core/auth/auth_state_change_source.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/features/keeper/screens/keeper_profile_screen.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/models/conversation.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_screen.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';

import 'package:totem_core/shared/logger.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';

import '../features/auth/screens/login_screen.dart';
import '../features/auth/screens/onboarding_screen.dart';
import '../features/auth/screens/pin_entry_screen.dart';
import '../features/auth/screens/profile_setup_screen.dart';
import '../features/blog/screens/blog_list_screen.dart';
import '../features/blog/screens/blog_screen.dart';
import '../features/home/screens/home_screen.dart';
import '../features/home/widgets/join_ongoing_session_card.dart';
import '../features/messages/screens/messages_screen.dart';
import '../features/messages/screens/new_message_screen.dart';
import '../features/messages/screens/compose_to_participants_screen.dart';
import '../features/messages/screens/session_participants_screen.dart';
import '../features/messages/screens/thread_screen.dart';
import '../features/profile/screens/profile_details_screen.dart';
import '../features/profile/screens/profile_screen.dart';
import '../features/spaces/screens/session_deep_link_screen.dart';
import '../features/spaces/screens/session_history.dart';
import '../features/spaces/screens/space_detail_screen.dart';
import '../features/spaces/screens/spaces_discovery_screen.dart';
import '../features/spaces/screens/subcribed_spaces.dart';

class BottomNavScaffold extends ConsumerWidget {
  const BottomNavScaffold({
    required this.child,
    required this.currentPath,
    super.key,
  });
  final Widget child;
  final String currentPath;

  static const double bottomNavHeight = 80;

  static List<HomeRoutes> get _visibleRoutes => HomeRoutes.values
      .where(
        (r) =>
            AppConfig.instance.environment != Environment.production ||
            r != HomeRoutes.messages,
      )
      .toList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final visibleRoutes = _visibleRoutes;
    final currentRoute = visibleRoutes.firstWhere(
      (route) => currentPath.startsWith(route.path),
      orElse: () => HomeRoutes.initialRoute,
    );

    final isNonHomeTabRoot =
        currentRoute != HomeRoutes.home && currentPath == currentRoute.path;

    return PopScope(
      canPop: !isNonHomeTabRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;

        if (isNonHomeTabRoot) {
          TotemRouter.instance.toHome(HomeRoutes.home);
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: switch (theme.brightness) {
          Brightness.dark => SystemUiOverlayStyle.light,
          Brightness.light => SystemUiOverlayStyle.dark,
        },
        child: Scaffold(
          body: OfflineIndicatorPage(child: child),
          extendBody: true,
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SafeArea(bottom: false, child: const JoinOngoingSessionCard()),
              ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(30),
                ),
                child: NavigationBar(
                  height: bottomNavHeight,
                  onDestinationSelected: (index) {
                    final route = visibleRoutes[index];
                    if (currentRoute == route) return;
                    if (route == HomeRoutes.spaces) {
                      ref
                        ..invalidate(mySessionsFilterProvider)
                        ..invalidate(selectedCategoryProvider);
                    }
                    logger.i('🛻 Navigating to: ${route.path}');
                    context.go(route.path);
                  },
                  selectedIndex: visibleRoutes.indexOf(currentRoute),
                  destinations: [
                    const NavigationDestination(
                      icon: TotemIcon(TotemIcons.home),
                      selectedIcon: TotemIcon(
                        TotemIcons.homeFilled,
                        fillColor: false,
                      ),
                      label: 'Home',
                    ),
                    const NavigationDestination(
                      icon: TotemIcon(TotemIcons.spaces),
                      selectedIcon: TotemIcon(
                        TotemIcons.spacesFilled,
                        fillColor: false,
                      ),
                      label: 'Sessions',
                    ),
                    const NavigationDestination(
                      icon: TotemIcon(TotemIcons.blog),
                      selectedIcon: TotemIcon(
                        TotemIcons.blogFilled,
                        fillColor: false,
                      ),
                      label: 'Blog',
                    ),
                    if (AppConfig.instance.environment !=
                        Environment.production)
                      const NavigationDestination(
                        icon: TotemIcon(TotemIcons.messages),
                        selectedIcon: TotemIcon(
                          TotemIcons.messagesFilled,
                          fillColor: false,
                        ),
                        label: 'Messages',
                      ),
                    const NavigationDestination(
                      icon: TotemIcon(TotemIcons.profile),
                      selectedIcon: TotemIcon(
                        TotemIcons.profileFilled,
                        fillColor: false,
                      ),
                      label: 'Profile',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String? _safeNextRoute(String? candidate) {
  if (candidate == null ||
      !candidate.startsWith('/') ||
      candidate.startsWith('//')) {
    return null;
  }
  final uri = Uri.tryParse(candidate);
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      !uri.path.startsWith('/')) {
    return null;
  }
  if (uri.path == RouteNames.welcome ||
      uri.path == RouteNames.onboarding ||
      uri.path.startsWith('/auth')) {
    return null;
  }
  return uri.toString();
}

String _loginWithNext(String? next) {
  final safeNext = _safeNextRoute(next);
  return safeNext == null
      ? RouteNames.login
      : Uri(
          path: RouteNames.login,
          queryParameters: {'next': safeNext},
        ).toString();
}

class AppTotemRouter extends TotemRouter {
  final _navigatorKey = GlobalKey<NavigatorState>();
  GoRouter? _router;
  String? _deferredNotificationLocation;
  foundation.AsyncValueGetter<bool>? _activeSessionNotificationHandler;
  String? _activeSessionNotificationSlug;
  bool _sessionNotificationRequiresConfirmation = false;
  Future<bool>? _sessionNotificationConfirmation;
  foundation.AsyncValueGetter<bool>? _sessionNotificationConfirmationHandler;
  foundation.AsyncValueGetter<bool>? _clearedSessionNotificationHandler;
  GoRouterRefreshStream? _refreshStream;

  final shellNavigatorKey = GlobalKey<StatefulNavigationShellState>();

  @override
  GlobalKey<NavigatorState> get navigatorKey => _navigatorKey;

  @override
  Uri get baseUri {
    return Uri.parse(AppConfig.instance.apiUrl);
  }

  @override
  void popOrHome([BuildContext? context]) {
    if (context != null) {
      final router = GoRouter.of(context);
      if (router.canPop()) {
        router.pop();
      } else {
        router.pushReplacementNamed(RouteNames.welcome);
      }
    } else if (navigatorKey.currentState?.canPop() ?? false) {
      navigatorKey.currentState?.pop();
    } else {
      navigatorKey.currentState?.pushReplacementNamed(RouteNames.welcome);
    }
  }

  @override
  void toHome([HomeRoutes route = HomeRoutes.initialRoute]) {
    if (shellNavigatorKey.currentState != null) {
      shellNavigatorKey.currentState?.goBranch(
        BottomNavScaffold._visibleRoutes.indexOf(route),
      );
    } else if (navigatorKey.currentContext != null) {
      navigatorKey.currentContext!.pushReplacement(RouteNames.welcome);
    }
  }

  @override
  Future<void> toKeeperProfile(BuildContext context, String userSlug) async {
    await context.push(RouteNames.keeperProfile(userSlug));
  }

  @override
  Future toSpaceSession(
    BuildContext context,
    String spaceSlug,
    String? sessionSlug, [
    bool replacement = false,
  ]) async {
    String route;
    if (sessionSlug != null) {
      route = RouteNames.spaceSession(spaceSlug, sessionSlug);
    } else {
      route = RouteNames.space(spaceSlug);
    }

    if (replacement) {
      return context.pushReplacement(route);
    } else {
      return context.push(route);
    }
  }

  @override
  Future<void> toSpaceSessionForRejoin(
    BuildContext context,
    String spaceSlug,
    String sessionSlug,
  ) async {
    final router = _router;
    if (router == null) return;
    final container = ProviderScope.containerOf(context);
    final authState = container.read(authControllerProvider);
    final routeUri = router.state.uri;
    final routePageKeys = router.routerDelegate.currentConfiguration.matches
        .map((match) => match.pageKey)
        .toList();
    final session = container.read(currentSessionProvider);
    if (session != null) await session.leave();
    if (!context.mounted ||
        !identical(container.read(authControllerProvider), authState) ||
        router.state.uri != routeUri ||
        !foundation.listEquals(
          router.routerDelegate.currentConfiguration.matches
              .map((match) => match.pageKey)
              .toList(),
          routePageKeys,
        )) {
      return;
    }
    context.pushReplacement(
      RouteNames.spaceSession(spaceSlug, sessionSlug),
      extra: true,
    );
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_onRouteChanged);
    _router = null;
    _refreshStream?.dispose();
    _refreshStream = null;
    _deferredNotificationLocation = null;
    _sessionNotificationRequiresConfirmation = false;
    _sessionNotificationConfirmation = null;
    _sessionNotificationConfirmationHandler = null;
    _clearedSessionNotificationHandler = null;
  }

  @override
  void setActiveSessionNotificationHandlerForSession(
    String sessionSlug,
    foundation.AsyncValueGetter<bool> handler,
  ) {
    _activeSessionNotificationHandler = handler;
    _activeSessionNotificationSlug = sessionSlug;
    if (_deferredNotificationLocation != null && _hasActiveSessionPanels) {
      _sessionNotificationRequiresConfirmation = true;
      _confirmDeferredSessionNotification();
    }
  }

  @override
  void clearActiveSessionNotificationHandlerForSession(
    String sessionSlug,
    foundation.AsyncValueGetter<bool> handler,
  ) {
    if (_activeSessionNotificationHandler == handler &&
        _activeSessionNotificationSlug == sessionSlug) {
      _activeSessionNotificationHandler = null;
      _activeSessionNotificationSlug = null;
      if (identical(_sessionNotificationConfirmationHandler, handler)) {
        _clearedSessionNotificationHandler = handler;
      } else {
        _deferredNotificationLocation = null;
        _sessionNotificationRequiresConfirmation = false;
        _sessionNotificationConfirmation = null;
        _sessionNotificationConfirmationHandler = null;
        _clearedSessionNotificationHandler = null;
      }
    }
  }

  void handleSessionNotification(SessionNotificationPayload payload) {
    final location = RouteNames.spaceSession(
      payload.spaceSlug,
      payload.sessionSlug,
    );
    final router = _router;
    if (router == null || router.routerDelegate.currentConfiguration.isEmpty) {
      _deferredNotificationLocation = location;
      return;
    }
    if (router.state.uri.path == location) return;

    if (_sessionNotificationConfirmation != null && !_hasActiveSessionPanels) {
      _deferredNotificationLocation = null;
      _sessionNotificationRequiresConfirmation = false;
      _clearedSessionNotificationHandler = null;
      _goToNotificationLocation(router, location);
      return;
    }

    if (_hasActiveSessionPanels &&
        _activeSessionNotificationSlug == payload.sessionSlug) {
      return;
    }

    if (_hasActiveSessionPanels) {
      _deferredNotificationLocation = location;
      _sessionNotificationRequiresConfirmation = true;
      _confirmDeferredSessionNotification();
      return;
    }

    _goToNotificationLocation(router, location);
  }

  bool get _hasActiveSessionPanels =>
      _activeSessionNotificationHandler != null &&
      _activeSessionNotificationSlug != null;

  void _confirmDeferredSessionNotification() {
    if (_deferredNotificationLocation == null ||
        _sessionNotificationConfirmation != null ||
        _sessionNotificationConfirmationHandler != null ||
        !_hasActiveSessionPanels ||
        _activeSessionNotificationHandler == null) {
      return;
    }
    final handler = _activeSessionNotificationHandler;
    if (handler == null) return;
    _sessionNotificationConfirmationHandler = handler;
    _clearedSessionNotificationHandler = null;
    unawaited(_confirmSessionNotification(handler));
  }

  Future<void> _confirmSessionNotification(
    foundation.AsyncValueGetter<bool> handler,
  ) async {
    Future<bool>? operation;
    try {
      operation = handler();
      _sessionNotificationConfirmation = operation;
      final confirmed = await operation;
      final handlerIsCurrent =
          identical(_activeSessionNotificationHandler, handler) ||
          (_activeSessionNotificationHandler == null &&
              identical(_clearedSessionNotificationHandler, handler));
      if (!handlerIsCurrent) return;
      final location = _deferredNotificationLocation;
      final router = _router;
      _deferredNotificationLocation = null;
      _sessionNotificationRequiresConfirmation = false;
      if (confirmed && location != null && router != null) {
        _goToNotificationLocation(router, location);
      }
    } catch (error, stackTrace) {
      if (identical(_activeSessionNotificationHandler, handler) ||
          identical(_clearedSessionNotificationHandler, handler)) {
        _deferredNotificationLocation = null;
        _sessionNotificationRequiresConfirmation = false;
      }
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to handle a session notification while in a room',
      );
    } finally {
      if (identical(_sessionNotificationConfirmationHandler, handler) &&
          (operation == null ||
              identical(_sessionNotificationConfirmation, operation))) {
        _sessionNotificationConfirmation = null;
        _sessionNotificationConfirmationHandler = null;
        _clearedSessionNotificationHandler = null;
        if (_deferredNotificationLocation != null && _hasActiveSessionPanels) {
          _confirmDeferredSessionNotification();
        }
      }
    }
  }

  void _onRouteChanged() {
    final router = _router;
    if (router == null || router.routerDelegate.currentConfiguration.isEmpty) {
      return;
    }
    final location = _deferredNotificationLocation;
    if (location == null) return;
    if (_sessionNotificationRequiresConfirmation ||
        _sessionNotificationConfirmation != null ||
        _hasActiveSessionPanels) {
      return;
    }
    if (router.state.uri.path == location) {
      _deferredNotificationLocation = null;
      return;
    }

    _deferredNotificationLocation = null;
    _goToNotificationLocation(router, location);
  }

  void _goToNotificationLocation(GoRouter router, String location) {
    try {
      router.go(location);
    } catch (error, stackTrace) {
      _deferredNotificationLocation = location;
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to navigate to a notification destination',
      );
    }
  }

  @override
  GoRouter createRouter(WidgetRef ref) {
    _refreshStream?.dispose();
    _refreshStream = GoRouterRefreshStream(
      ref.read(authStateChangeSourceProvider).stream,
    );

    final router = GoRouter(
      navigatorKey: navigatorKey,
      initialLocation: '/',
      debugLogDiagnostics: true,
      refreshListenable: _refreshStream,
      observers: [PosthogObserver(), SentryNavigatorObserver()],
      redirect: (context, state) async {
        logger.i('🛻 Router State Change: ${state.fullPath}');

        final isAuthRoute = state.matchedLocation.startsWith('/auth');
        final isOnboardingRoute =
            state.matchedLocation == RouteNames.onboarding;
        final isWelcomeRoute =
            state.matchedLocation == RouteNames.welcome; // '/'
        final nextRoute = _safeNextRoute(state.uri.queryParameters['next']);

        final authState = ref.read(authControllerProvider);
        final isAuthStateResolved =
            authState.status != AuthStatus.initial &&
            authState.status != AuthStatus.loading;
        if (!isAuthStateResolved) {
          if (isAuthRoute || isWelcomeRoute) return null;
          final pendingRoute =
              nextRoute ??
              (isOnboardingRoute ? null : _safeNextRoute(state.uri.toString()));
          return Uri(
            path: RouteNames.welcome,
            queryParameters: {'next': ?pendingRoute},
          ).toString();
        }

        final isLoggedIn = authState.status == AuthStatus.authenticated;
        final onboardingCompleted = isOnboardingCompleted(authState);

        // Unauthenticated flow
        if (!isLoggedIn) {
          final hasSeenWelcomeOnboarding = await ref.read(
            hasSeenWelcomeOnboardingProvider.future,
          );

          if (isWelcomeRoute) {
            // First-time users stay on welcome; returning users go to login
            return hasSeenWelcomeOnboarding ? _loginWithNext(nextRoute) : null;
          }

          // Auth pages are allowed when logged out
          if (isAuthRoute) return null;

          // Any other route requires auth
          return _loginWithNext(nextRoute ?? state.uri.toString());
        }

        // Logged-in flow
        if (!onboardingCompleted) {
          // Force onboarding until completed
          return isOnboardingRoute
              ? null
              : Uri(
                  path: RouteNames.onboarding,
                  queryParameters: {
                    'next':
                        ?(nextRoute ??
                        (!isAuthRoute && !isWelcomeRoute
                            ? state.uri.toString()
                            : null)),
                  },
                ).toString();
        }

        // Logged-in and onboarded: keep them off incomplete onboarding and
        // authentication routes, honoring the safe destination when present.
        if (isOnboardingRoute || isAuthRoute || isWelcomeRoute) {
          return nextRoute ?? RouteNames.home;
        }

        return null;
      },
      routes: [
        GoRoute(
          path: RouteNames.welcome,
          name: RouteNames.welcome,
          builder: (context, state) => OnboardingScreen(
            nextRoute: _safeNextRoute(state.uri.queryParameters['next']),
          ),
        ),
        // Auth routes (no bottom nav)
        GoRoute(
          path: RouteNames.login,
          name: RouteNames.login,
          builder: (context, state) {
            final nextRoute = _safeNextRoute(state.uri.queryParameters['next']);
            return LoginScreen(nextRoute: nextRoute);
          },
        ),
        GoRoute(
          path: RouteNames.pinEntry,
          name: RouteNames.pinEntry,
          builder: (context, state) {
            final String email =
                (state.uri.queryParameters['email']) ??
                ((state.extra as Map?)?['email'] as String?) ??
                '';
            final nextRoute = _safeNextRoute(
              state.uri.queryParameters['next'] ??
                  ((state.extra as Map?)?['nextRoute'] as String?),
            );
            return PinEntryScreen(email: email, nextRoute: nextRoute);
          },
        ),
        // Onboarding (no bottom nav)
        GoRoute(
          path: RouteNames.onboarding,
          name: RouteNames.onboarding,
          builder: (context, state) => const ProfileSetupScreen(),
        ),

        // Shell route for screens with bottom navigation
        StatefulShellRoute.indexedStack(
          key: shellNavigatorKey,
          parentNavigatorKey: navigatorKey,
          builder: (context, state, child) {
            return HeroControllerScope(
              controller: MaterialApp.createMaterialHeroController(),
              child: BottomNavScaffold(
                currentPath: state.matchedLocation,
                child: child,
              ),
            );
          },
          branches: [
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: RouteNames.home,
                  name: RouteNames.home,
                  pageBuilder: (context, state) => CustomTransitionPage(
                    key: state.pageKey,
                    child: const SentryDisplayWidget(child: HomeScreen()),
                    transitionsBuilder:
                        (context, animation, secondaryAnimation, child) {
                          return FadeTransition(
                            opacity: animation,
                            child: child,
                          );
                        },
                    transitionDuration: const Duration(milliseconds: 200),
                  ),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: RouteNames.spaces,
                  name: RouteNames.spaces,
                  pageBuilder: (context, state) => CustomTransitionPage(
                    key: state.pageKey,
                    child: const SentryDisplayWidget(
                      child: SpacesDiscoveryScreen(),
                    ),
                    transitionsBuilder:
                        (context, animation, secondaryAnimation, child) {
                          return FadeTransition(
                            opacity: animation,
                            child: child,
                          );
                        },
                    transitionDuration: const Duration(milliseconds: 200),
                  ),
                ),
              ],
            ),
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: RouteNames.blog,
                  name: RouteNames.blog,
                  builder: (context, state) =>
                      const SentryDisplayWidget(child: BlogListScreen()),
                ),
              ],
            ),
            if (AppConfig.instance.environment != Environment.production)
              StatefulShellBranch(
                routes: <RouteBase>[
                  GoRoute(
                    path: RouteNames.messages,
                    name: RouteNames.messages,
                    pageBuilder: (context, state) => CustomTransitionPage(
                      key: state.pageKey,
                      child: const SentryDisplayWidget(child: MessagesScreen()),
                      transitionsBuilder:
                          (context, animation, secondaryAnimation, child) {
                            return FadeTransition(
                              opacity: animation,
                              child: child,
                            );
                          },
                      transitionDuration: const Duration(milliseconds: 200),
                    ),
                  ),
                ],
              ),
            StatefulShellBranch(
              routes: <RouteBase>[
                GoRoute(
                  path: RouteNames.profile,
                  name: RouteNames.profile,
                  pageBuilder: (context, state) => CustomTransitionPage(
                    key: state.pageKey,
                    child: const ProfileScreen(),
                    transitionsBuilder:
                        (context, animation, secondaryAnimation, child) {
                          return FadeTransition(
                            opacity: animation,
                            child: child,
                          );
                        },
                    transitionDuration: const Duration(milliseconds: 200),
                  ),
                  routes: [
                    GoRoute(
                      path: RouteNames.profileDetail,
                      name: RouteNames.profileDetail,
                      builder: (context, state) => const ProfileDetailsScreen(),
                    ),
                    GoRoute(
                      path: RouteNames.subscribedSpaces,
                      name: RouteNames.subscribedSpaces,
                      builder: (context, state) =>
                          const SubscribedSpacesScreen(),
                    ),
                    GoRoute(
                      path: RouteNames.sessionHistory,
                      name: RouteNames.sessionHistory,
                      builder: (context, state) => const SessionHistoryScreen(),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),

        GoRoute(
          path: RouteNames.newMessage,
          name: RouteNames.newMessage,
          builder: (context, state) => const NewMessageScreen(),
        ),

        // These screens currently rehydrate from `state.extra` (pushed from
        // session details). A hard refresh / deep link has no extra, so we
        // show [ErrorScreen] instead of throwing a cast error.
        GoRoute(
          path: RouteNames.sessionParticipants(':sessionSlug'),
          name: RouteNames.sessionParticipants(':sessionSlug'),
          builder: (context, state) {
            final extra = state.extra;
            if (extra is! SessionDetailSchema) {
              return const ErrorScreen();
            }
            return SessionParticipantsScreen(session: extra);
          },
        ),

        GoRoute(
          path: RouteNames.composeToParticipants(':sessionSlug'),
          name: RouteNames.composeToParticipants(':sessionSlug'),
          builder: (context, state) {
            final extra = state.extra;
            if (extra is! SessionDetailSchema) {
              return const ErrorScreen();
            }
            return ComposeToParticipantsScreen(session: extra);
          },
        ),

        GoRoute(
          path: RouteNames.messageThread(':conversationId'),
          name: RouteNames.messageThread(':conversationId'),
          builder: (context, state) {
            final conversationId = state.pathParameters['conversationId'] ?? '';
            final extra = state.extra;
            if (extra is! Conversation) {
              return const ErrorScreen();
            }
            return ThreadScreen(
              conversationId: conversationId,
              conversation: extra,
            );
          },
        ),

        GoRoute(
          path: RouteNames.space(':slug'),
          name: RouteNames.space(':slug'),
          builder: (context, state) {
            final slug = state.pathParameters['slug'] ?? '';
            return SentryDisplayWidget(child: SpaceDetailScreen(slug: slug));
          },
        ),

        GoRoute(
          path: RouteNames.spaceEvent(':sessionSlug'),
          name: RouteNames.spaceEvent(':sessionSlug'),
          builder: (context, state) {
            final sessionSlug = state.pathParameters['sessionSlug'] ?? '';
            return SentryDisplayWidget(
              child: SessionDeepLinkScreen(sessionSlug: sessionSlug),
            );
          },
        ),

        GoRoute(
          path: RouteNames.spaceSession(':spaceSlug', ':sessionSlug'),
          name: RouteNames.spaceSession(':spaceSlug', ':sessionSlug'),
          builder: (context, state) {
            final spaceSlug = state.pathParameters['spaceSlug'] ?? '';
            final sessionSlug = state.pathParameters['sessionSlug'];
            return SentryDisplayWidget(
              child: SpaceDetailScreen(
                slug: spaceSlug,
                sessionSlug: sessionSlug,
                continueToPrejoin: state.extra == true,
              ),
            );
          },
        ),

        GoRoute(
          path: RouteNames.keeperProfile(':slug'),
          name: RouteNames.keeperProfile(':slug'),
          builder: (context, state) {
            final slug = state.pathParameters['slug'] ?? '';
            return SentryDisplayWidget(child: KeeperProfileScreen(slug: slug));
          },
        ),

        GoRoute(
          path: RouteNames.blogPost(':slug'),
          name: RouteNames.blogPost(':slug'),
          builder: (context, state) {
            final slug = state.pathParameters['slug'] ?? '';
            return SentryDisplayWidget(child: BlogScreen(slug: slug));
          },
        ),

        GoRoute(
          path: RouteNames.session(':slug'),
          name: RouteNames.session(':slug'),
          builder: (context, state) {
            final slug = state.pathParameters['slug'] ?? '';
            return SentryDisplayWidget(child: PreJoinScreen(sessionSlug: slug));
          },
        ),
      ],
      errorBuilder: (context, state) => const ErrorScreen(),
    );
    _router = router;
    router.routerDelegate.addListener(_onRouteChanged);
    _onRouteChanged();
    return router;
  }

  @override
  void setTabCloseConfirmationEnabled(bool enabled) {
    // TODO(totem): Enable picture in picture
  }
}
