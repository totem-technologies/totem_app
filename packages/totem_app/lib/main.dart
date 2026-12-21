import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_app/features/auth/services/firebase_messaging_service.dart';
import 'package:totem_app/features/auth/services/notifications_service.dart';
import 'package:totem_app/firebase_options.dart';
import 'package:totem_app/navigation/app_router.dart';
import 'package:totem_app/widgets/update_alert.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/messages/providers/conversations_provider.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/permissions/notification_permissions.dart';
import 'package:totem_core/shared/assets.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared_main.dart';

Future<void> main() async {
  try {
    await sharedMain(
      TotemApp(),
      () async {
        await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform,
        );
        TotemRouter.instance = AppTotemRouter();
        unawaited(NotificationsService.instance.initialize());
      },
      providerOverrides: [
        authControllerProvider.overrideWith(MobileAuthController.new),
        notificationPermissionsProvider.overrideWith(
          (ref) => ref.read(firebaseMessagingServiceProvider),
        ),
      ],
    );
  } on ConfigError catch (error, stackTrace) {
    // Broken build, not a runtime issue. Print to stderr and hard-exit so
    // CI smoke tests fail loudly instead of hanging on the native splash.
    stderr
      ..writeln('FATAL: $error')
      ..writeln(stackTrace);
    exit(1);
  }
}

class TotemApp extends ConsumerStatefulWidget {
  const TotemApp({super.key});

  @override
  ConsumerState<TotemApp> createState() => _AppState();
}

class _AppState extends ConsumerState<TotemApp> with WidgetsBindingObserver {
  late final GoRouter _router;
  late final AppTotemRouter _appRouter;
  late final NotificationInteractionHandler _notificationHandler;
  late final MessageReceivedHandler _messageReceivedHandler;
  late final MessageNotificationHandler _messageNotificationHandler;
  bool _imagesPrecached = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appRouter = TotemRouter.instance as AppTotemRouter;
    _router = _appRouter.createRouter(ref);
    _notificationHandler = _appRouter.handleSessionNotification;
    _messageReceivedHandler = _refreshMessages;
    _messageNotificationHandler = () {
      _refreshMessages();
      _appRouter.handleMessageNotification();
    };
    NotificationsService.instance.attachInteractionHandler(
      _notificationHandler,
    );
    NotificationsService.instance.attachMessageReceivedHandler(
      _messageReceivedHandler,
    );
    NotificationsService.instance.attachMessageNotificationHandler(
      _messageNotificationHandler,
    );
    final notifications = ref.read(notificationsProvider);
    unawaited(
      ref
          .read(notificationPermissionsProvider)
          .request()
          .whenComplete(notifications.refreshPermissionStatus),
    );
  }

  void _refreshMessages() {
    ref.invalidate(conversationsProvider);
    final auth = ref.read(authControllerProvider);
    final accountSlug = auth.user?.slug.value;
    if (auth.status == AuthStatus.authenticated && accountSlug != null) {
      unawaited(
        ref
            .read(inboxUnreadProvider(accountSlug).notifier)
            .refresh(force: true)
            .catchError((Object _) {}),
      );
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_imagesPrecached) {
      _imagesPrecached = true;
      final authController = ref.read(mobileAuthControllerProvider);
      if (!authController.isOnboardingCompleted) {
        for (final path in <String>[
          TotemImageAssets.onboarding1,
          TotemImageAssets.onboarding2,
          TotemImageAssets.onboarding3,
        ]) {
          precacheImage(AssetImage(path, package: 'totem_core'), context);
        }
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationsService.instance.detachInteractionHandler(
      _notificationHandler,
    );
    NotificationsService.instance.detachMessageReceivedHandler(
      _messageReceivedHandler,
    );
    NotificationsService.instance.detachMessageNotificationHandler(
      _messageNotificationHandler,
    );
    _appRouter.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authControllerProvider, (previous, next) {
      _router.refresh();
    });

    return MaterialApp.router(
      title: 'Totem',
      theme: AppTheme.lightTheme,
      themeMode: ThemeMode.light,
      debugShowCheckedModeBanner: false,
      routerConfig: _router,
      builder: (context, child) {
        final app = MediaQuery.withClampedTextScaling(
          minScaleFactor: 0.8,
          maxScaleFactor: 1.5,
          child: child!,
        );
        if (Platform.isAndroid || Platform.isIOS) {
          return TotemUpgradeAlert(
            navigatorKey: TotemRouter.instance.navigatorKey,
            child: app,
          );
        }
        return app;
      },
    );
  }
}
