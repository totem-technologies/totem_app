import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:thermal/thermal.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_app/features/auth/services/firebase_messaging_service.dart';
import 'package:totem_app/features/auth/services/notifications_service.dart';
import 'package:totem_app/firebase_options.dart';
import 'package:totem_app/navigation/app_router.dart';
import 'package:totem_app/widgets/update_alert.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/config/theme.dart';

import 'package:totem_core/features/permissions/notification_permissions.dart';
import 'package:totem_core/shared/assets.dart';
import 'package:totem_core/shared/breadcrumb.dart';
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
  StreamSubscription<ThermalStatus>? _thermalSubscription;
  bool _imagesPrecached = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appRouter = TotemRouter.instance as AppTotemRouter;
    _router = _appRouter.createRouter(ref);
    _notificationHandler = _appRouter.handleSessionNotification;
    _startThermalDiagnostics();
    NotificationsService.instance.attachInteractionHandler(
      _notificationHandler,
    );
    final notifications = ref.read(notificationsProvider);
    unawaited(
      ref
          .read(notificationPermissionsProvider)
          .request()
          .whenComplete(notifications.refreshPermissionStatus),
    );
  }

  void _startThermalDiagnostics() {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return;
    }

    try {
      _thermalSubscription = Thermal().onThermalStatusChanged.distinct().listen(
        (status) => addBreadcrumb(
          'device.thermal',
          'Thermal status changed',
          data: {'status': status.name},
        ),
        onError: (Object _, StackTrace _) {},
      );
    } catch (_) {
      // Device diagnostics must never affect app startup.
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
    try {
      unawaited(_thermalSubscription?.cancel().catchError((Object _) {}));
    } catch (_) {
      // Device diagnostics must not affect app teardown.
    }
    WidgetsBinding.instance.removeObserver(this);
    NotificationsService.instance.detachInteractionHandler(
      _notificationHandler,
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
