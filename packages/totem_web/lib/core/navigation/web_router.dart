import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart' show kIsWasm;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';

import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/keeper/repositories/keeper_repository.dart';
import 'package:totem_core/features/messages/providers/message_sync_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';
import 'package:totem_core/features/sessions/pre_join/pre_join_screen.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_web/core/navigation/browser_environment.dart';
import 'package:url_launcher/url_launcher_string.dart';

class WebTotemRouter extends TotemRouter {
  WebTotemRouter({BrowserEnvironment? browser})
    : _browser = browser ?? BrowserEnvironment();

  final BrowserEnvironment _browser;
  final _navigatorKey = GlobalKey<NavigatorState>();
  GoRouterRefreshStream? _refreshStream;
  StreamSubscription<AuthState>? _authSubscription;
  bool _keeperContactActive = false;
  ({DialogRoute<void> route, NavigatorState navigator, String accountEmail})?
  _keeperDialog;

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
    _authSubscription?.cancel();
    final authController = ref.read(authControllerProvider.notifier);
    _refreshStream = GoRouterRefreshStream(authController.authStateChanges);
    _authSubscription = authController.authStateChanges.listen(
      _closeKeeperDialogForAccountChange,
    );

    return GoRouter(
      initialLocation: '/',
      refreshListenable: _refreshStream,
      observers: [SentryNavigatorObserver()],
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const _WebRedirectScreen(),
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
                final account = ref.watch(authControllerProvider).user;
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
                return SentryDisplayWidget(
                  child: PreJoinScreen(
                    sessionSlug: slug,
                    onMessageKeeper: account == null
                        ? null
                        : (recipientSlug) => _openKeeperConversation(
                            context: context,
                            ref: ref,
                            recipientSlug: recipientSlug,
                            sessionSlug: slug,
                            accountEmail: account.email,
                          ),
                  ),
                );
              },
            );
          },
        ),
      ],
      errorBuilder: (context, state) => const ErrorScreen(),
    );
  }

  Future<void> _openKeeperConversation({
    required BuildContext context,
    required WidgetRef ref,
    required String recipientSlug,
    required String sessionSlug,
    required String accountEmail,
  }) async {
    if (_keeperContactActive) return;
    _keeperContactActive = true;
    try {
      if (ref.read(authControllerProvider).user?.email != accountEmail) return;
      final conversation = await ref
          .read(messagesRepositoryProvider)
          .openConversation(recipientSlug);
      if (!context.mounted ||
          ref.read(authControllerProvider).user?.email != accountEmail) {
        return;
      }
      final route = DialogRoute<void>(
        context: context,
        barrierDismissible: true,
        builder: (dialogContext) => _KeeperConversationDialog(
          conversationId: conversation.id,
          canSend: conversation.canSend,
          sessionSlug: sessionSlug,
        ),
      );
      final navigator = Navigator.of(context, rootNavigator: true);
      _keeperDialog = (
        route: route,
        navigator: navigator,
        accountEmail: accountEmail,
      );
      try {
        await navigator.push(route);
      } finally {
        if (identical(_keeperDialog?.route, route)) _keeperDialog = null;
      }
    } finally {
      _keeperContactActive = false;
    }
  }

  void _closeKeeperDialogForAccountChange(AuthState state) {
    final keeperDialog = _keeperDialog;
    if (keeperDialog == null ||
        state.user?.email == keeperDialog.accountEmail) {
      return;
    }
    _keeperDialog = null;
    if (keeperDialog.route.isActive) {
      keeperDialog.navigator.removeRoute(keeperDialog.route);
    }
  }

  @override
  void dispose() {
    _refreshStream?.dispose();
    _authSubscription?.cancel();
    _refreshStream = null;
    _authSubscription = null;
    _keeperDialog = null;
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
    launchUrlString(buildHomeUrl(route), webOnlyWindowName: '_self');
  }

  @override
  Future<void> toKeeperProfile(BuildContext context, String userSlug) async {
    final container = ProviderScope.containerOf(context);
    final profile = await container.read(
      keeperProfileProvider(userSlug).future,
    );
    if (profile.username.value case final username?) {
      launchUrlString(
        baseUri.resolve('keeper/$username/').toString(),
        webOnlyWindowName: '_self',
      );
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
      launchUrlString(
        baseUri.resolve('spaces/session/$sessionSlug').toString(),
        webOnlyWindowName: '_self',
      );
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

class _KeeperConversationDialog extends ConsumerStatefulWidget {
  const _KeeperConversationDialog({
    required this.conversationId,
    required this.canSend,
    required this.sessionSlug,
  });

  final String conversationId;
  final bool canSend;
  final String sessionSlug;

  @override
  ConsumerState<_KeeperConversationDialog> createState() =>
      _KeeperConversationDialogState();
}

class _KeeperConversationDialogState
    extends ConsumerState<_KeeperConversationDialog> {
  MessageSync? _messageSync;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reportVisibility();
  }

  @override
  void didUpdateWidget(covariant _KeeperConversationDialog oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.conversationId != widget.conversationId) {
      _messageSync?.clearVisibleConversation(oldWidget.conversationId);
      _reportVisibility();
    }
  }

  void _reportVisibility() {
    final conversationId = widget.conversationId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.conversationId != conversationId) return;
      final messageSync = ref.read(messageSyncProvider.notifier);
      _messageSync = messageSync;
      if (ModalRoute.of(context)?.isCurrent == true) {
        messageSync.setVisibleConversation(conversationId);
      } else {
        messageSync.clearVisibleConversation(conversationId);
      }
    });
  }

  @override
  void dispose() {
    _messageSync?.clearVisibleConversation(widget.conversationId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(20),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 640,
          maxHeight: size.height * 0.82,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: Column(
              children: [
                ListTile(
                  title: const Text('Message Keeper'),
                  trailing: IconButton(
                    tooltip: MaterialLocalizations.of(
                      context,
                    ).closeButtonTooltip,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: PrivateThreadContent(
                    conversationId: widget.conversationId,
                    canSend: widget.canSend,
                    sessionSlug: widget.sessionSlug,
                    padding: const EdgeInsetsDirectional.all(16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WebRedirectScreen extends StatefulWidget {
  const _WebRedirectScreen();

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
    scheduleMicrotask(_performBrowserRedirect);
  }

  Future<void> _performBrowserRedirect() async {
    final uri = TotemRouter.instance.baseUri;
    await launchUrlString(uri.toString(), webOnlyWindowName: '_self');
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold();
  }
}
