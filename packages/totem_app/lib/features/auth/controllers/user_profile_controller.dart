import 'dart:async';
import 'dart:io';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/repositories/user_profile_repository.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/core/services/analytics_service.dart';
import 'package:totem_core/core/services/local_storage_service.dart';
import 'package:totem_core/shared/logger.dart';

part 'user_profile_controller.g.dart';

@Riverpod(keepAlive: true)
class UserProfileController extends _$UserProfileController {
  @override
  FutureOr<void> build() {}

  UserRepository get _userRepository => ref.read(userRepositoryProvider);
  AnalyticsService get _analyticsService => ref.read(analyticsProvider);
  MobileAuthController get _authController =>
      ref.read(mobileAuthControllerProvider);

  /// Check if the user has seen the welcome onboarding screens before
  Future<bool> get hasSeenWelcomeOnboarding async {
    return ref.read(localStorageServiceProvider).hasSeenWelcomeOnboarding();
  }

  /// Mark that the user has completed the welcome onboarding screens
  Future<void> markWelcomeOnboardingCompleted() async {
    await ref
        .read(localStorageServiceProvider)
        .markWelcomeOnboardingCompleted();
    _analyticsService.logEvent('welcome_onboarding_completed');
  }

  Future<void> completeOnboarding({
    required String firstName,
    required int? age,
    required ReferralChoices? referralSource,
    required Set<SpaceCategories> interestTopics,
    required bool newsletterConsent,
    String? referralOther,
  }) async {
    if (!_authController.isAuthenticated || _authController.user == null) {
      throw Exception('User not authenticated for onboarding.');
    }

    final userSlug = _authController.user!.slug.value;
    if (userSlug == null) {
      throw StateError('Authenticated user has no account identifier.');
    }
    state = const AsyncLoading();

    var mutationSucceeded = false;
    var reconciliationAttempted = false;
    try {
      _ensureAccount(userSlug);
      await _userRepository.updateCurrentUserProfile(
        name: firstName,
        newsletterConsent: newsletterConsent,
      );
      mutationSucceeded = true;

      _ensureAccount(userSlug);
      await _userRepository.completeOnboarding(
        interestTopics: interestTopics.map((e) => e.slug).toSet(),
        referralSource: referralSource,
        referralOther: referralOther,
        yearBorn: age == null ? null : (DateTime.now().year - age),
      );
      mutationSucceeded = true;

      reconciliationAttempted = true;
      await _reconcileUser(userSlug);

      logger.i('🔑 Onboard completed!');

      if (referralSource != null) {
        _analyticsService.logEvent(
          'referral_source',
          parameters: {
            'source': referralSource,
            'user_type': 'new_user',
            'signup_flow_step': 3,
          },
        );
      }

      _analyticsService.logEvent('onboarding_completed');
      state = const AsyncData(null);
    } catch (error, stackTrace) {
      if (mutationSucceeded && !reconciliationAttempted) {
        await _reconcileAfterFailure(userSlug);
      }
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: '🔑 Failed to complete onboarding',
      );
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  Future<void> updateUserProfile({
    String? name,
    String? email,
    File? profileImage,
    ProfileAvatarTypeEnum? profileAvatarType,
    String? avatarSeed,
  }) async {
    if (!_authController.isAuthenticated || _authController.user == null) {
      throw Exception('Cannot update profile when user is not authenticated.');
    }

    if (profileImage == null &&
        avatarSeed == null &&
        profileAvatarType == null &&
        name == null &&
        email == null) {
      throw Exception(
        'At least one profile field must be provided for update.',
      );
    }

    final userSlug = _authController.user!.slug.value;
    if (userSlug == null) {
      throw StateError('Authenticated user has no account identifier.');
    }
    state = const AsyncLoading();

    var mutationSucceeded = false;
    var reconciliationAttempted = false;
    try {
      if (profileImage != null) {
        _ensureAccount(userSlug);
        final imageUpdateSuccess = await _userRepository
            .updateCurrentUserProfilePicture(profileImage);
        if (!imageUpdateSuccess) {
          throw StateError('Failed to update profile image.');
        }
        mutationSucceeded = true;
      }

      final currentUser = _authController.user!;
      final newName = name != null && currentUser.name.value != name
          ? name
          : null;
      final newEmail = email != null && currentUser.email != email
          ? email
          : null;
      final newProfileAvatarType =
          profileAvatarType != null &&
              currentUser.profileAvatarType != profileAvatarType
          ? profileAvatarType
          : null;
      final newAvatarSeed =
          avatarSeed != null && currentUser.profileAvatarSeed != avatarSeed
          ? avatarSeed
          : null;

      if (newName != null ||
          newEmail != null ||
          newProfileAvatarType != null ||
          newAvatarSeed != null) {
        _ensureAccount(userSlug);
        await _userRepository.updateCurrentUserProfile(
          name: newName,
          email: newEmail,
          profileAvatarType: newProfileAvatarType,
          avatarSeed: newAvatarSeed,
        );
        mutationSucceeded = true;
      }

      reconciliationAttempted = true;
      await _reconcileUser(userSlug);
      state = const AsyncData(null);
    } catch (error, stackTrace) {
      if (mutationSucceeded && !reconciliationAttempted) {
        await _reconcileAfterFailure(userSlug);
      }
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Failed to update profile',
      );
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }

  void _ensureAccount(String userSlug) {
    if (!_authController.isAuthenticated ||
        _authController.user?.slug.value != userSlug) {
      throw StateError('Authenticated user changed during profile mutation.');
    }
  }

  Future<void> _reconcileUser(String userSlug) async {
    _ensureAccount(userSlug);
    final refreshedUser = await _userRepository.currentUser;
    _ensureAccount(userSlug);
    if (refreshedUser.slug.value != userSlug) {
      throw StateError(
        'Server returned a different user during profile mutation.',
      );
    }
    _authController.syncUser(refreshedUser);
  }

  Future<void> _reconcileAfterFailure(String userSlug) async {
    try {
      await _reconcileUser(userSlug);
    } catch (reconciliationError, reconciliationStackTrace) {
      ErrorHandler.logError(
        reconciliationError,
        stackTrace: reconciliationStackTrace,
        message: 'Failed to reconcile profile after mutation failure',
      );
    }
  }
}
