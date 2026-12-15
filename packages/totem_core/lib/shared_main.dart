import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/services/analytics_service.dart';
import 'package:totem_core/core/services/observer_service.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';

const _sentryRelease = String.fromEnvironment('SENTRY_RELEASE');
const _sentryDist = String.fromEnvironment('SENTRY_DIST');

Future<void> sharedMain(
  Widget app,
  AsyncCallback init, {
  List<Override> providerOverrides = const [],
}) async {
  // Install Sentry's binding before anything else triggers binding init
  // (e.g. AppConfig.build via rootBundle). SentryWidgetsFlutterBinding is
  // a no-op if a different WidgetsBinding has already been created, so
  // its frame-timing instrumentation requires being first.
  SentryWidgetsFlutterBinding.ensureInitialized();
  AppConfig.instance = await AppConfig.build();

  try {
    Future<void> launch(Widget rootChild) async {
      await init();
      _initializeBestEffortServices();
      runApp(
        ProviderScope(
          observers: [ObserverService()],
          overrides: providerOverrides,
          retry: _retryPolicy,
          child: _AuthBootstrap(child: rootChild),
        ),
      );
    }

    final dsn = AppConfig.instance.sentryDsn;
    if (dsn != null && dsn.isNotEmpty) {
      await SentryFlutter.init(
        _configureSentry,
        appRunner: () => launch(SentryWidget(child: app)),
      );
    } else {
      await launch(app);
    }
  } catch (error, stackTrace) {
    ErrorHandler.logError(
      error,
      stackTrace: stackTrace,
      message: 'App startup failed',
    );
    runApp(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          debugShowCheckedModeBanner: false,
          home: const ErrorScreen(hideAppBar: true),
        ),
      ),
    );
  }
}

class _AuthBootstrap extends ConsumerStatefulWidget {
  const _AuthBootstrap({required this.child});

  final Widget child;

  @override
  ConsumerState<_AuthBootstrap> createState() => _AuthBootstrapState();
}

class _AuthBootstrapState extends ConsumerState<_AuthBootstrap> {
  late final Future<void> _authCheck;
  var _authFailed = false;

  @override
  void initState() {
    super.initState();
    _authCheck = ref
        .read(authControllerProvider.notifier)
        .checkExistingAuth()
        .catchError((Object error, StackTrace stackTrace) {
          ErrorHandler.logError(
            error,
            stackTrace: stackTrace,
            message: 'App startup failed',
          );
          _authFailed = true;
        });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _authCheck,
    builder: (context, snapshot) {
      if (_authFailed || snapshot.hasError) {
        return MaterialApp(
          theme: AppTheme.lightTheme,
          debugShowCheckedModeBanner: false,
          home: const ErrorScreen(hideAppBar: true),
        );
      }
      return snapshot.connectionState == ConnectionState.done
          ? widget.child
          : const SizedBox.shrink();
    },
  );
}

/// Riverpod retries failed providers by default (exponential backoff, up to
/// 10 attempts). RepositoryUtils owns API retries, so a terminal, reported
/// repository failure must not start another retry loop at the provider layer.
/// A 4xx is also a definitive response and must never be retried.
Duration? _retryPolicy(int retryCount, Object error) {
  // RepositoryUtils owns retries and reports only the terminal failure. Do not
  // start a second retry loop at the provider layer for the same failure.
  if (ErrorHandler.wasReported(error) || error is AppException) return null;
  if (error is ApiError && error.statusCode < 500) return null;
  return ProviderContainer.defaultRetry(retryCount, error);
}

void _configureSentry(SentryFlutterOptions options) {
  final config = AppConfig.instance;
  options
    ..environment = config.environment.name
    ..dsn = config.sentryDsn
    ..navigatorKey = TotemRouter.instance.navigatorKey
    ..sendDefaultPii = false
    ..tracesSampleRate = config.isDevelopment ? 1.0 : 0.1
    ..attachScreenshot = true
    ..attachViewHierarchy = true
    ..enableAutoPerformanceTracing = true
    ..enableTimeToFullDisplayTracing = true
    ..enableTombstone = true;
  if (_sentryRelease.isNotEmpty) options.release = _sentryRelease;
  if (_sentryDist.isNotEmpty) options.dist = _sentryDist;
}

void _initializeBestEffortServices() {
  try {
    AnalyticsService.instance.initialize();
  } catch (e, stackTrace) {
    ErrorHandler.logError(
      e,
      stackTrace: stackTrace,
      message: 'Service initialization error',
    );
  }
}
