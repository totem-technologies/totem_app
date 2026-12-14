import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_app/features/auth/controllers/user_profile_controller.dart';

import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/router.dart';

class TestMobileAuthController extends MobileAuthController {
  TestMobileAuthController({AuthState? initialState})
    : _initialState = initialState ?? AuthState.unauthenticated();

  final AuthState _initialState;

  AsyncValueSetter<String>? _onRequestPin;
  AsyncValueSetter<String>? _onVerifyPin;
  int _requestPinCalls = 0;
  int _verifyPinCalls = 0;

  void setRequestPinHandler(AsyncValueSetter<String> handler) =>
      _onRequestPin = handler;

  void setVerifyPinHandler(AsyncValueSetter<String> handler) =>
      _onVerifyPin = handler;

  int requestPinCallCount() => _requestPinCalls;
  int verifyPinCallCount() => _verifyPinCalls;

  @override
  AuthState build() => _initialState;

  @override
  Future<void> requestPin(String email) async {
    _requestPinCalls++;
    await _onRequestPin?.call(email);
  }

  @override
  Future<void> verifyPin(String pin) async {
    _verifyPinCalls++;
    await _onVerifyPin?.call(pin);
  }

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> logout() async {}
}

class TestUserProfileController extends UserProfileController {
  int _markWelcomeCalls = 0;
  int _completeOnboardingCalls = 0;
  AsyncCallback? _onMarkWelcome;
  AsyncCallback? _onCompleteOnboarding;

  void setMarkWelcomeHandler(AsyncCallback handler) => _onMarkWelcome = handler;

  void setCompleteOnboardingHandler(AsyncCallback handler) =>
      _onCompleteOnboarding = handler;

  int markWelcomeCallCount() => _markWelcomeCalls;
  int completeOnboardingCallCount() => _completeOnboardingCalls;

  @override
  FutureOr<void> build() {}

  @override
  Future<void> markWelcomeOnboardingCompleted() async {
    _markWelcomeCalls++;
    await _onMarkWelcome?.call();
  }

  @override
  Future<void> completeOnboarding({
    required String firstName,
    required int? age,
    required ReferralChoices? referralSource,
    required Set<SpaceCategories> interestTopics,
    required bool newsletterConsent,
    String? referralOther,
  }) async {
    _completeOnboardingCalls++;
    await _onCompleteOnboarding?.call();
  }
}

void configureAuthScreenTests() {
  AppConfig? previousConfig;
  try {
    previousConfig = AppConfig.instance;
  } on StateError {
    // The first test in this library has no application config to restore.
  }

  final testConfig = AppConfig(
    environment: Environment.development,
    apiUrl: 'https://test.example.com/',
    liveKitUrl: 'wss://test.livekit.cloud',
    maxPinAttempts: 3,
    vapidKey: null,
    analyticsEnabled: false,
    sentryDsn: null,
    posthogApiKey: null,
    posthogHost: 'https://us.i.posthog.com',
    privacyPolicyUrl: Uri.parse('https://example.com/privacy'),
    termsOfServiceUrl: Uri.parse('https://example.com/tos'),
    communityGuidelinesUrl: Uri.parse('https://example.com/guidelines'),
  );
  AppConfig.instance = testConfig;
  addTearDown(() {
    AppConfig.instance = previousConfig ?? testConfig;
  });
}

Future<GoRouter> pumpAuthScreen(
  WidgetTester tester, {
  required Widget screen,
  required String initialPath,
  required List<Override> overrides,
  List<GoRoute> additionalRoutes = const [],
}) async {
  final destinationRoutes = <GoRoute>[
    GoRoute(
      path: RouteNames.login,
      builder: (_, _) => const Text('login destination'),
    ),
    GoRoute(
      path: RouteNames.pinEntry,
      builder: (_, _) => const Text('pin destination'),
    ),
    GoRoute(
      path: RouteNames.onboarding,
      builder: (_, _) => const Text('onboarding destination'),
    ),
    GoRoute(
      path: RouteNames.home,
      builder: (_, _) => const Text('home destination'),
    ),
    GoRoute(
      path: RouteNames.welcome,
      builder: (_, _) => const Text('welcome destination'),
    ),
    ...additionalRoutes,
  ];
  final routes = <GoRoute>[
    GoRoute(path: initialPath, builder: (_, _) => screen),
    ...destinationRoutes.where((route) => route.path != initialPath),
  ];

  final router = GoRouter(initialLocation: initialPath, routes: routes);

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: mui.MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => mui.ScaffoldMessenger(
          child: mui.Scaffold(body: child ?? const SizedBox.shrink()),
        ),
      ),
    ),
  );
  await tester.pump();
  return router;
}

Future<void> disposeAuthScreenTest(WidgetTester tester, GoRouter router) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  router.dispose();
}
