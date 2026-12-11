import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWasm;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/keeper/repositories/keeper_repository.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_screen.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_web/core/navigation/browser_environment.dart';
import 'package:url_launcher/url_launcher_string.dart';

class WebTotemRouter extends TotemRouter {
  WebTotemRouter({
    BrowserEnvironment? browser,
    void Function(Object error, StackTrace? stackTrace, String message)?
    onNavigationError,
  }) : _browser = browser ?? BrowserEnvironment(),
       _onNavigationError = onNavigationError ?? _reportNavigationError;

  final BrowserEnvironment _browser;
  final void Function(Object error, StackTrace? stackTrace, String message)
  _onNavigationError;

  static void _reportNavigationError(
    Object error,
    StackTrace? stackTrace,
    String message,
  ) {
    ErrorHandler.logError(error, stackTrace: stackTrace, message: message);
  }

  final _navigatorKey = GlobalKey<NavigatorState>();
  GoRouterRefreshStream? _refreshStream;

  @override
  Uri get baseUri {
    final scheme = _browser.currentUri.scheme;
    final host = _browser.currentUri.host;
    return Uri(scheme: scheme, host: host, path: '/');
  }

  @override
  GlobalKey<NavigatorState> get navigatorKey => _navigatorKey;

  @override
  GoRouter createRouter(WidgetRef ref) {
    _refreshStream?.dispose();
    final authController = ref.read(authControllerProvider.notifier);
    _refreshStream = GoRouterRefreshStream(authController.authStateChanges);

    return GoRouter(
      initialLocation: '/',
      refreshListenable: _refreshStream,
      observers: [SentryNavigatorObserver()],
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => _WebRedirectScreen(
            onRedirect: () => _launchBrowserUrl(baseUri.toString()),
          ),
        ),
        GoRoute(
          path: '/__version',
          builder: (context, state) => _VersionScreen(browser: _browser),
        ),
        GoRoute(
          path: '/:slug',
          builder: (context, state) {
            final slug = state.pathParameters['slug'] ?? '';
            return Consumer(
              builder: (context, ref, child) {
                ref.listen(sessionProvider(slug), (prev, next) {
                  next.maybeWhen(
                    data: (data) {
                      if (data.title.isNotEmpty) {
                        _browser.setDocumentTitle('Totem - ${data.title}');
                      }
                    },
                    orElse: () {},
                  );
                });
                return child!;
              },
              child: SentryDisplayWidget(
                child: PreJoinScreen(sessionSlug: slug),
              ),
            );
          },
        ),
      ],
      errorBuilder: (context, state) => const ErrorScreen(),
    );
  }

  @override
  void dispose() {
    _refreshStream?.dispose();
    _refreshStream = null;
  }

  @override
  void setTabCloseConfirmationEnabled(bool enabled) {
    _browser.setTabCloseConfirmationEnabled(enabled);
  }

  VoidCallback? _pageExitHandler;

  @override
  void setPageExitHandler(VoidCallback? onExit) {
    _pageExitHandler = onExit;
    _browser.setPageExitHandler(onExit);
  }

  @override
  void clearPageExitHandler(VoidCallback onExit) {
    if (_pageExitHandler == onExit) setPageExitHandler(null);
  }

  @override
  void popOrHome([BuildContext? context]) {
    if (context != null) {
      if (context.canPop()) {
        context.pop();
        return;
      }
    }

    toHome();
  }

  String buildHomeUrl(HomeRoutes route) {
    switch (route) {
      case HomeRoutes.home:
        return baseUri.resolve('users/dashboard/').toString();
      case HomeRoutes.spaces:
        return baseUri.resolve('spaces/').toString();
      case HomeRoutes.blog:
        return baseUri.resolve('blog/').toString();
      case HomeRoutes.profile:
        return baseUri.resolve('users/profile/').toString();
      case HomeRoutes.messages:
        throw UnimplementedError();
    }
  }

  @override
  void toHome([HomeRoutes route = HomeRoutes.initialRoute]) {
    _launchBrowserUrl(buildHomeUrl(route));
  }

  @override
  Future<void> toKeeperProfile(BuildContext context, String userSlug) async {
    final container = ProviderScope.containerOf(context);
    final profile = await container.read(
      keeperProfileProvider(userSlug).future,
    );
    if (profile.username.value case final username?) {
      await _launchBrowserUrl(baseUri.resolve('keeper/$username/').toString());
    }
  }

  @override
  Future<void> toSpaceSession(
    BuildContext context,
    String spaceSlug,
    String? sessionSlug, [
    bool replacement = false,
  ]) async {
    if (sessionSlug != null) {
      await _launchBrowserUrl(
        baseUri.resolve('spaces/session/$sessionSlug').toString(),
      );
    }
  }

  Future<void> _launchBrowserUrl(String url) async {
    try {
      final launched = await launchUrlString(url, webOnlyWindowName: '_self');
      if (!launched) {
        _onNavigationError(
          StateError('Could not launch URL: $url'),
          null,
          'Browser navigation failed',
        );
      }
    } catch (error, stackTrace) {
      _onNavigationError(error, stackTrace, 'Browser navigation failed: $url');
    }
  }

  @override
  Future<void> toSpaceSessionForRejoin(
    BuildContext context,
    String spaceSlug,
    String sessionSlug,
  ) async {
    setTabCloseConfirmationEnabled(false);
    _browser.reload();
  }
}

class _VersionScreen extends StatefulWidget {
  const _VersionScreen({required this.browser});

  final BrowserEnvironment browser;

  @override
  State<_VersionScreen> createState() => _VersionScreenState();
}

class _VersionScreenState extends State<_VersionScreen> {
  String _version = 'Loading…';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final yaml = await rootBundle.loadString('pubspec.yaml');
      for (final line in yaml.split('\n')) {
        final trimmed = line.trimLeft();
        if (trimmed.startsWith('version:')) {
          _version = trimmed.substring('version:'.length).trim();
          break;
        }
      }
    } catch (_) {
      _version = 'unknown';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Version')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            SelectableText(_version, style: theme.textTheme.headlineMedium),
            SelectableText(
              'Loaded from: ${widget.browser.entrypointBaseUri ?? 'unknown'}',
            ),
            const SelectableText('Build: ${kIsWasm ? 'Wasm' : 'JavaScript'}'),
          ],
        ),
      ),
    );
  }
}

class _WebRedirectScreen extends StatefulWidget {
  const _WebRedirectScreen({required this.onRedirect});

  final Future<void> Function() onRedirect;

  @override
  State<_WebRedirectScreen> createState() => _WebRedirectScreenState();
}

class _WebRedirectScreenState extends State<_WebRedirectScreen> {
  bool _redirected = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_redirected) return;
    _redirected = true;
    scheduleMicrotask(() => unawaited(widget.onRedirect()));
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold();
  }
}
