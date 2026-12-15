import 'dart:async';

import 'package:checks/checks.dart';
import 'package:material_ui/material_ui.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_app/features/auth/controllers/user_profile_controller.dart';
import 'package:totem_app/features/auth/screens/profile_setup_screen.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/models/category_filter_schema.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/shared/router.dart';

import 'auth_screen_test_support.dart';

void main() {
  setUp(configureAuthScreenTests);

  testWidgets('submits selected unknown category slug from topics', (
    tester,
  ) async {
    final profile = TestUserProfileController();
    final router = await _pumpProfile(
      tester,
      profile,
      loadCategories: () async => const [
        CategoryFilterSchema(name: 'Unlisted topic', slug: 'unlisted-topic'),
      ],
    );

    await _openProfileTab(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Alex');
    await tester.enterText(find.byType(TextFormField).at(1), '29');
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.pumpAndSettle();

    check(profile.completeOnboardingCalls).equals(0);
    check(find.text('Unlisted topic').evaluate().length).equals(1);
    await tester.tap(find.text('Unlisted topic'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    check(profile.completeOnboardingCalls).equals(1);
    check(profile.submittedInterestTopics!).deepEquals({'unlisted-topic'});
    check(find.text('Suggested sessions').evaluate().length).equals(1);
    await disposeAuthScreenTest(tester, router);
  });

  testWidgets('loads categories on demand and filters recommendations', (
    tester,
  ) async {
    var categoryLoads = 0;
    const categories = [
      CategoryFilterSchema(name: 'Community Care', slug: 'community-care'),
    ];
    var recommendationRequests = 0;
    final profile = TestUserProfileController();
    final router = await _pumpProfile(
      tester,
      profile,
      loadCategories: () async {
        categoryLoads++;
        return categories;
      },
      onRecommendationsRequested: () => recommendationRequests++,
    );
    check(categoryLoads).equals(0);

    await _openProfileTab(tester);
    check(categoryLoads).equals(0);
    await tester.enterText(find.byType(TextFormField).at(0), 'Alex');
    await tester.enterText(find.byType(TextFormField).at(1), '29');
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.pumpAndSettle();

    check(categoryLoads).equals(1);
    check(find.text('Community Care').evaluate().length).equals(1);
    await tester.tap(find.text('Community Care'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    check(recommendationRequests).equals(1);
    check(find.text("Couldn't load suggestions.").evaluate().length).equals(1);

    await disposeAuthScreenTest(tester, router);
  });

  testWidgets('keeps topic loading and content through page transitions', (
    tester,
  ) async {
    final categories = Completer<List<CategoryFilterSchema>>();
    final profile = TestUserProfileController();
    final router = await _pumpProfile(
      tester,
      profile,
      loadCategories: () => categories.future,
    );

    await _openProfileTab(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Alex');
    await tester.enterText(find.byType(TextFormField).at(1), '29');
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));

    check(find.byType(CircularProgressIndicator).evaluate().length).equals(1);
    await tester.pump(const Duration(milliseconds: 75));
    await tester.pump(const Duration(milliseconds: 250));
    check(find.byType(CircularProgressIndicator).evaluate().length).equals(1);
    categories.complete(const [
      CategoryFilterSchema(name: 'Community Care', slug: 'community-care'),
    ]);
    await tester.pumpAndSettle();
    check(find.byType(CheckboxListTile).evaluate().length).equals(1);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 125));
    check(find.byType(CheckboxListTile).evaluate().length).equals(1);
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pumpAndSettle();
    await disposeAuthScreenTest(tester, router);
  });

  testWidgets('retries category loading after a server error', (tester) async {
    var categoryLoads = 0;
    final profile = TestUserProfileController();
    final router = await _pumpProfile(
      tester,
      profile,
      loadCategories: () async {
        if (categoryLoads++ == 0) throw StateError('categories unavailable');
        return const [
          CategoryFilterSchema(name: 'Community Care', slug: 'community-care'),
        ];
      },
    );

    await _openProfileTab(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Alex');
    await tester.enterText(find.byType(TextFormField).at(1), '29');
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.pumpAndSettle();
    check(find.text("Couldn't load topics.").evaluate().length).equals(1);

    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    check(find.text('Community Care').evaluate().length).equals(1);
    await disposeAuthScreenTest(tester, router);
  });

  testWidgets('continues onboarding when categories are empty or unavailable', (
    tester,
  ) async {
    for (final loadCategories
        in <Future<List<CategoryFilterSchema>> Function()>[
          () async => const [],
          () async => throw StateError('categories unavailable'),
        ]) {
      final profile = TestUserProfileController();
      final router = await _pumpProfile(
        tester,
        profile,
        loadCategories: loadCategories,
      );

      await _openProfileTab(tester);
      await tester.enterText(find.byType(TextFormField).at(0), 'Alex');
      await tester.enterText(find.byType(TextFormField).at(1), '29');
      await tester.ensureVisible(
        find.widgetWithText(ElevatedButton, 'Continue'),
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();

      check(find.text('Suggested sessions').evaluate().length).equals(1);
      check(profile.completeOnboardingCalls).equals(1);
      await disposeAuthScreenTest(tester, router);
    }
  });

  testWidgets('validates required profile fields before submission', (
    tester,
  ) async {
    final profile = TestUserProfileController();
    final router = await _pumpProfile(tester, profile);

    await _openProfileTab(tester);
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.pump();

    check(profile.completeOnboardingCalls).equals(0);
    check(
      tester.widgetList(find.text('Please enter your age')),
    ).length.equals(1);
    await disposeAuthScreenTest(tester, router);
  });

  testWidgets('prevents duplicate profile submissions while saving', (
    tester,
  ) async {
    final completion = Completer<void>();
    final profile = TestUserProfileController()
      ..onCompleteOnboarding = () => completion.future;
    final router = await _pumpProfile(tester, profile);

    await _openProfileTab(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Alex');
    await tester.enterText(find.byType(TextFormField).at(1), '29');
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.pumpAndSettle();
    check(profile.completeOnboardingCalls).equals(0);

    await tester.tap(find.text('Next'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pump();

    check(profile.completeOnboardingCalls).equals(1);
    check(
      tester
          .widget<ElevatedButton>(find.widgetWithText(ElevatedButton, 'Next'))
          .onPressed,
    ).isNull();

    completion.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    check(find.text('Suggested sessions').evaluate().length).equals(1);
    await disposeAuthScreenTest(tester, router);
  });

  testWidgets('allows retrying onboarding submission after failure', (
    tester,
  ) async {
    var attempts = 0;
    final profile = TestUserProfileController()
      ..onCompleteOnboarding = () async {
        if (attempts++ == 0) throw AppNetworkException.timeout();
      };
    final router = await _pumpProfile(tester, profile);

    await _openProfileTab(tester);
    await tester.enterText(find.byType(TextFormField).at(0), 'Alex');
    await tester.enterText(find.byType(TextFormField).at(1), '29');
    await tester.ensureVisible(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.tap(find.widgetWithText(ElevatedButton, 'Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    check(profile.completeOnboardingCalls).equals(1);
    check(find.text('Something Went Wrong').evaluate().length).equals(1);
    check(find.text('Retry').evaluate().length).equals(1);
    check(find.text('Topics').evaluate().length).equals(1);
    check(router.state.uri.path).equals(RouteNames.onboarding);

    profile.onCompleteOnboarding = () async {};
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    check(profile.completeOnboardingCalls).equals(2);
    check(find.text('Suggested sessions').evaluate().length).equals(1);
    await disposeAuthScreenTest(tester, router);
  });
}

Future<GoRouter> _pumpProfile(
  WidgetTester tester,
  TestUserProfileController profile, {
  Future<List<CategoryFilterSchema>> Function()? loadCategories,
  void Function()? onRecommendationsRequested,
}) {
  return pumpAuthScreen(
    tester,
    screen: const ProfileSetupScreen(),
    initialPath: RouteNames.onboarding,
    overrides: [
      listSpaceCategoriesProvider.overrideWith(
        (ref) =>
            loadCategories?.call() ??
            Future.value(const [
              CategoryFilterSchema(
                name: 'Community Care',
                slug: 'community-care',
              ),
            ]),
      ),
      authControllerProvider.overrideWith(() => TestMobileAuthController()),
      mobileAuthControllerProvider.overrideWith(
        (ref) => TestMobileAuthController(),
      ),
      getRecommendedSessionsProvider(
        categorySlugs: CategorySlugs(['community-care']),
        limit: 10,
      ).overrideWith((ref) async {
        onRecommendationsRequested?.call();
        throw StateError('recommendation failed');
      }),
      getRecommendedSessionsProvider(
        categorySlugs: CategorySlugs(const []),
        limit: 10,
      ).overrideWith((ref) => []),
      getRecommendedSessionsProvider(
        categorySlugs: CategorySlugs(['unlisted-topic']),
        limit: 10,
      ).overrideWith((ref) => []),
      userProfileControllerProvider.overrideWith(() => profile),
    ],
  );
}

Future<void> _openProfileTab(WidgetTester tester) async {
  await tester.tap(find.text('Agree and Continue'));
  await tester.pumpAndSettle();
}
