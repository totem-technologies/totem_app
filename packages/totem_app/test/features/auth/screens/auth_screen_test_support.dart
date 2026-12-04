import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' as mui;
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;

import 'package:totem_app/features/auth/controllers/user_profile_controller.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/router.dart';

import '../controllers/auth_test_support.dart';

class TestUserProfileController extends UserProfileController {
  int markWelcomeCalls = 0;
  int completeOnboardingCalls = 0;
  AsyncCallback? onMarkWelcome;
  AsyncCallback? onCompleteOnboarding;

  @override
  FutureOr<void> build() {}

  @override
  Future<void> markWelcomeOnboardingCompleted() async {
    markWelcomeCalls++;
    await onMarkWelcome?.call();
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
    completeOnboardingCalls++;
    await onCompleteOnboarding?.call();
  }
}

void configureAuthScreenTests() => setupTestAppConfig(maxPinAttempts: 3);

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
  addTearDown(() => disposeAuthScreenTest(tester, router));

  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: mui.MaterialApp.router(
        theme: AppTheme.lightTheme,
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
