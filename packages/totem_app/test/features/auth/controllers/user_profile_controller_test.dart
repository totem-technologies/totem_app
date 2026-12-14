import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:checks/checks.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_app/features/auth/controllers/user_profile_controller.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/auth/repositories/user_profile_repository.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/core/services/analytics_service.dart';
import 'package:totem_core/core/services/local_storage_service.dart';

import 'auth_test_support.dart';

// --- Mocks ---
class MockMobileAuthController extends Mock implements MobileAuthController {}

class _TestAuthController extends AuthController {
  _TestAuthController(this.getAuthState);

  final AuthState Function() getAuthState;

  @override
  AuthState build() => getAuthState();

  @override
  Future<void> logout() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> checkExistingAuth() async {}
}

class MockFile extends Mock implements File {}

void main() {
  setUpAll(() {
    AppConfig.instance = AppConfig(
      environment: Environment.development,
      apiUrl: 'https://test.example.com/',
      liveKitUrl: 'wss://test.livekit.cloud',
      maxPinAttempts: 5,
      vapidKey: null,
      analyticsEnabled: false,
      sentryDsn: null,
      posthogApiKey: null,
      posthogHost: 'https://us.i.posthog.com',
      privacyPolicyUrl: Uri.parse('https://example.com/privacy'),
      termsOfServiceUrl: Uri.parse('https://example.com/tos'),
      communityGuidelinesUrl: Uri.parse('https://example.com/guidelines'),
    );
  });

  late MockUserRepository mockUserRepository;
  late MockAnalyticsService mockAnalyticsService;
  late MockMobileAuthController mockAuthController;
  late MockLocalStorageService mockLocalStorageService;
  late ProviderContainer container;
  late AuthState currentAuthState;

  void setAuthState(AuthState authState) {
    currentAuthState = authState;
    container.invalidate(authControllerProvider);
  }

  void setAuthenticatedUser(UserSchema? user) {
    setAuthState(
      user == null
          ? AuthState.unauthenticated()
          : AuthState.authenticated(user: user),
    );
  }

  setUp(() {
    currentAuthState = AuthState.unauthenticated();
    mockUserRepository = MockUserRepository();
    mockAnalyticsService = MockAnalyticsService();
    mockAuthController = MockMobileAuthController();
    mockLocalStorageService = MockLocalStorageService();

    container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(
          () => _TestAuthController(() => currentAuthState),
        ),
        userRepositoryProvider.overrideWithValue(mockUserRepository),
        analyticsProvider.overrideWithValue(mockAnalyticsService),
        mobileAuthControllerProvider.overrideWithValue(mockAuthController),
        localStorageServiceProvider.overrideWithValue(mockLocalStorageService),
      ],
    );
  });

  tearDown(() {
    container.dispose();
  });

  UserProfileController getController() =>
      container.read(userProfileControllerProvider.notifier);

  group('UserProfileController - Welcome Onboarding', () {
    test('hasSeenWelcomeOnboarding reads local storage', () async {
      when(
        () => mockLocalStorageService.hasSeenWelcomeOnboarding(),
      ).thenAnswer((_) async => true);

      final result = await container.read(
        hasSeenWelcomeOnboardingProvider.future,
      );

      check(result).equals(true);
      verify(
        () => mockLocalStorageService.hasSeenWelcomeOnboarding(),
      ).called(1);
    });

    test(
      'markWelcomeOnboardingCompleted updates local storage and logs event',
      () async {
        when(
          () => mockLocalStorageService.markWelcomeOnboardingCompleted(),
        ).thenAnswer((_) async {});
        when(
          () => mockAnalyticsService.logEvent(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenReturn(null);

        await getController().markWelcomeOnboardingCompleted();

        verify(
          () => mockLocalStorageService.markWelcomeOnboardingCompleted(),
        ).called(1);
        verify(
          () => mockAnalyticsService.logEvent('welcome_onboarding_completed'),
        ).called(1);
      },
    );
  });

  group('UserProfileController - completeOnboarding', () {
    test('throws Exception if user is unauthenticated', () async {
      await check(
        getController().completeOnboarding(
          firstName: 'John',
          age: 30,
          referralSource: null,
          interestTopics: {SpaceCategories.allies},
          newsletterConsent: true,
        ),
      ).throws<Exception>();
    });

    test('successfully completes onboarding and syncs user', () async {
      final mockUser = testUserSchema(slug: '1', name: 'John');
      final mockUpdatedUser = testUserSchema(slug: '1', name: 'John Doe');

      setAuthenticatedUser(mockUser);

      when(
        () => mockUserRepository.updateCurrentUserProfile(
          name: any(named: 'name'),
          newsletterConsent: any(named: 'newsletterConsent'),
        ),
      ).thenAnswer((_) async => mockUpdatedUser);

      when(
        () => mockUserRepository.currentUser,
      ).thenAnswer((_) async => mockUpdatedUser);

      when(
        () => mockUserRepository.completeOnboarding(
          interestTopics: any(named: 'interestTopics'),
          referralSource: any(named: 'referralSource'),
          referralOther: any(named: 'referralOther'),
          yearBorn: any(named: 'yearBorn'),
        ),
      ).thenAnswer((_) async => OnboardSchema(hopes: Omittable('Sports')));

      when(
        () => mockAnalyticsService.logEvent(
          any(),
          parameters: any(named: 'parameters'),
        ),
      ).thenReturn(null);

      await getController().completeOnboarding(
        firstName: 'John Doe',
        age: 30,
        referralSource: null,
        interestTopics: {SpaceCategories.allies},
        newsletterConsent: true,
      );

      verify(() => mockAuthController.syncUser(mockUpdatedUser)).called(1);
      verify(
        () => mockAnalyticsService.logEvent('onboarding_completed'),
      ).called(1);

      check(
        container.read(userProfileControllerProvider),
      ).equals(const AsyncData<void>(null));
    });
  });

  group('UserProfileController - updateUserProfile', () {
    test('throws assertion error if unauthenticated', () async {
      await check(
        getController().updateUserProfile(name: 'Jane'),
      ).throws<Exception>();
    });

    test('updates image successfully and fetches refreshed user', () async {
      final mockUser = testUserSchema(slug: '1', name: 'John');
      final mockRefreshedUser = testUserSchema(
        slug: '1',
        name: 'John',
        profileAvatarSeed: 'new_seed',
      );
      final mockFile = MockFile();

      setAuthenticatedUser(mockUser);

      when(
        () => mockUserRepository.updateCurrentUserProfilePicture(mockFile),
      ).thenAnswer((_) async => true);

      when(
        () => mockUserRepository.currentUser,
      ).thenAnswer((_) async => mockRefreshedUser);

      await getController().updateUserProfile(profileImage: mockFile);
      verify(
        () => mockUserRepository.updateCurrentUserProfilePicture(mockFile),
      ).called(1);
      verify(() => mockUserRepository.currentUser).called(1);
      verify(() => mockAuthController.syncUser(mockRefreshedUser)).called(1);
    });

    test(
      'reconciles image success when a later metadata mutation fails',
      () async {
        final user = testUserSchema(slug: '1', name: 'John');
        final serverUser = testUserSchema(
          slug: '1',
          name: 'John',
          profileAvatarSeed: 'uploaded',
        );
        final file = MockFile();
        setAuthenticatedUser(user);
        when(
          () => mockUserRepository.updateCurrentUserProfilePicture(file),
        ).thenAnswer((_) async => true);
        when(
          () => mockUserRepository.updateCurrentUserProfile(
            name: 'Jane',
            email: any(named: 'email'),
            profileAvatarType: any(named: 'profileAvatarType'),
            avatarSeed: any(named: 'avatarSeed'),
          ),
        ).thenThrow(StateError('metadata failed'));
        when(
          () => mockUserRepository.currentUser,
        ).thenAnswer((_) async => serverUser);

        await check(
          getController().updateUserProfile(profileImage: file, name: 'Jane'),
        ).throws<StateError>();

        verify(() => mockUserRepository.currentUser).called(1);
        verify(() => mockAuthController.syncUser(serverUser)).called(1);
      },
    );

    test(
      'does not reconcile or sync after authenticated account changes',
      () async {
        final originalUser = testUserSchema(slug: '1', name: 'John');
        final otherUser = testUserSchema(slug: '2', name: 'Other');
        final file = MockFile();
        setAuthenticatedUser(originalUser);
        when(
          () => mockUserRepository.updateCurrentUserProfilePicture(file),
        ).thenAnswer((_) async {
          setAuthenticatedUser(otherUser);
          return true;
        });
        when(
          () => mockUserRepository.updateCurrentUserProfile(
            name: 'Jane',
            email: any(named: 'email'),
            profileAvatarType: any(named: 'profileAvatarType'),
            avatarSeed: any(named: 'avatarSeed'),
          ),
        ).thenAnswer((_) async => originalUser);

        await check(
          getController().updateUserProfile(profileImage: file, name: 'Jane'),
        ).throws<StateError>();

        verifyNever(
          () => mockUserRepository.updateCurrentUserProfile(
            name: any(named: 'name'),
            email: any(named: 'email'),
            profileAvatarType: any(named: 'profileAvatarType'),
            avatarSeed: any(named: 'avatarSeed'),
          ),
        );
        verifyNever(() => mockUserRepository.currentUser);
        verifyNever(() => mockAuthController.syncUser(originalUser));
      },
    );

    test(
      'profile image failure is reported and a later retry can succeed',
      () async {
        final file = MockFile();
        final refreshed = testUserSchema(
          slug: '1',
          name: 'John',
          profileAvatarSeed: 'new_seed',
        );
        setAuthenticatedUser(testUserSchema(slug: '1', name: 'John'));
        when(
          () => mockUserRepository.updateCurrentUserProfilePicture(file),
        ).thenThrow(StateError('upload failed'));

        await check(
          getController().updateUserProfile(profileImage: file),
        ).throws<StateError>();

        reset(mockUserRepository);
        when(
          () => mockUserRepository.updateCurrentUserProfilePicture(file),
        ).thenAnswer((_) async => true);
        when(
          () => mockUserRepository.currentUser,
        ).thenAnswer((_) async => refreshed);

        await getController().updateUserProfile(profileImage: file);
        verify(() => mockAuthController.syncUser(refreshed)).called(1);
      },
    );

    test(
      'profile metadata failure does not sync a partial user and can recover',
      () async {
        final updated = testUserSchema(slug: '1', name: 'Jane');
        setAuthenticatedUser(testUserSchema(slug: '1', name: 'John'));
        when(
          () => mockUserRepository.updateCurrentUserProfile(
            name: 'Jane',
            email: any(named: 'email'),
            profileAvatarType: any(named: 'profileAvatarType'),
            avatarSeed: any(named: 'avatarSeed'),
          ),
        ).thenThrow(StateError('save failed'));

        await check(
          getController().updateUserProfile(name: 'Jane'),
        ).throws<StateError>();

        reset(mockUserRepository);
        when(
          () => mockUserRepository.updateCurrentUserProfile(
            name: 'Jane',
            email: any(named: 'email'),
            profileAvatarType: any(named: 'profileAvatarType'),
            avatarSeed: any(named: 'avatarSeed'),
          ),
        ).thenAnswer((_) async => updated);
        when(
          () => mockUserRepository.currentUser,
        ).thenAnswer((_) async => updated);

        await getController().updateUserProfile(name: 'Jane');
        verify(() => mockAuthController.syncUser(updated)).called(1);
      },
    );

    test(
      'refresh failure after image update is surfaced as a failed save',
      () async {
        final file = MockFile();
        setAuthenticatedUser(testUserSchema(slug: '1', name: 'John'));
        when(
          () => mockUserRepository.updateCurrentUserProfilePicture(file),
        ).thenAnswer((_) async => true);
        when(
          () => mockUserRepository.currentUser,
        ).thenThrow(StateError('refresh failed'));

        await check(
          getController().updateUserProfile(profileImage: file),
        ).throws<StateError>();
      },
    );

    test(
      'updates meta profile data successfully and syncs user directly',
      () async {
        final mockUser = testUserSchema(slug: '1', name: 'John');
        final mockUpdatedUser = testUserSchema(
          slug: '1',
          name: 'John Doe',
          email: 'john@doe.com',
        );

        setAuthenticatedUser(mockUser);

        when(
          () => mockUserRepository.updateCurrentUserProfile(
            name: any(named: 'name'),
            email: any(named: 'email'),
            profileAvatarType: any(named: 'profileAvatarType'),
            avatarSeed: any(named: 'avatarSeed'),
          ),
        ).thenAnswer((_) async => mockUpdatedUser);

        when(
          () => mockUserRepository.currentUser,
        ).thenAnswer((_) async => mockUpdatedUser);

        await getController().updateUserProfile(
          name: 'John Doe',
          email: 'john@doe.com',
        );
        verify(
          () => mockUserRepository.updateCurrentUserProfile(
            name: 'John Doe',
            email: 'john@doe.com',
          ),
        ).called(1);
        verify(() => mockAuthController.syncUser(mockUpdatedUser)).called(1);
        verify(() => mockUserRepository.currentUser).called(1);
      },
    );
  });
}
