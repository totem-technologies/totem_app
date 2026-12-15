import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;

import 'package:totem_app/features/auth/controllers/user_profile_controller.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/router.dart';

import '../../../support/fake_mobile_auth_controller.dart';

export '../../../support/fake_mobile_auth_controller.dart'
    show FakeMobileAuthController;

typedef TestMobileAuthController = FakeMobileAuthController;

class TestUserProfileController extends UserProfileController {
  int _markWelcomeCalls = 0;
  int _completeOnboardingCalls = 0;
  AsyncCallback? _onMarkWelcome;
  AsyncCallback? _onCompleteOnboarding;
  Future<void> Function({
    String? name,
    String? email,
    File? profileImage,
    ProfileAvatarTypeEnum? profileAvatarType,
    String? avatarSeed,
  })?
  _onUpdateUserProfile;
  int _updateUserProfileCalls = 0;

  void setMarkWelcomeHandler(AsyncCallback handler) => _onMarkWelcome = handler;

  void setCompleteOnboardingHandler(AsyncCallback handler) =>
      _onCompleteOnboarding = handler;

  void setUpdateUserProfileHandler(
    Future<void> Function({
      String? name,
      String? email,
      File? profileImage,
      ProfileAvatarTypeEnum? profileAvatarType,
      String? avatarSeed,
    })
    handler,
  ) => _onUpdateUserProfile = handler;

  int updateUserProfileCallCount() => _updateUserProfileCalls;
  int markWelcomeCallCount() => _markWelcomeCalls;
  int completeOnboardingCallCount() => _completeOnboardingCalls;

  @override
  FutureOr<void> build() {}

  @override
  Future<void> updateUserProfile({
    String? name,
    String? email,
    File? profileImage,
    ProfileAvatarTypeEnum? profileAvatarType,
    String? avatarSeed,
  }) {
    _updateUserProfileCalls++;
    return _onUpdateUserProfile?.call(
          name: name,
          email: email,
          profileImage: profileImage,
          profileAvatarType: profileAvatarType,
          avatarSeed: avatarSeed,
        ) ??
        Future<void>.value();
  }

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
