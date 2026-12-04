import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:flutter_test/flutter_test.dart';

import 'package:mocktail/mocktail.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/auth/repositories/user_profile_repository.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/services/analytics_service.dart';
import 'package:totem_core/core/services/local_storage_service.dart';

class MockUserRepository extends Mock implements UserRepository {}

class MockAnalyticsService extends Mock implements AnalyticsService {}

class MockLocalStorageService extends Mock implements LocalStorageService {}

class TestMobileAuthController extends MobileAuthController {
  TestMobileAuthController({AuthState? initialState})
    : _currentState = initialState ?? AuthState.unauthenticated();

  AuthState _currentState;
  final _authChanges = StreamController<AuthState>.broadcast();
  AsyncValueSetter<String>? onRequestPin;
  AsyncValueSetter<String>? onVerifyPin;
  int requestPinCalls = 0;
  int verifyPinCalls = 0;

  @override
  AuthState build() {
    ref.onDispose(_authChanges.close);
    return _currentState;
  }

  @override
  Stream<AuthState> get authStateChanges => _authChanges.stream;

  @override
  bool get isAuthenticated => _currentState.status == AuthStatus.authenticated;

  @override
  bool get isAuthStateResolved =>
      _currentState.status != AuthStatus.initial &&
      _currentState.status != AuthStatus.loading;

  @override
  bool get isOnboardingCompleted =>
      isAuthenticated && (_currentState.user?.name.value?.isNotEmpty ?? false);

  @override
  UserSchema? get user => _currentState.user;

  void emit(AuthState nextState) {
    _currentState = nextState;
    _authChanges.add(nextState);
  }

  @override
  Future<void> requestPin(String email) async {
    requestPinCalls++;
    await onRequestPin?.call(email);
  }

  @override
  Future<void> verifyPin(String pin) async {
    verifyPinCalls++;
    await onVerifyPin?.call(pin);
  }

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> logout() async {}
}

void setupTestAppConfig({
  Environment environment = Environment.development,
  int maxPinAttempts = 5,
}) {
  AppConfig? previousConfig;
  try {
    previousConfig = AppConfig.instance;
  } on StateError {
    // The first test in this library has no application config to restore.
  }

  final testConfig = AppConfig(
    environment: environment,
    apiUrl: 'https://test.example.com/',
    liveKitUrl: 'wss://test.livekit.cloud',
    maxPinAttempts: maxPinAttempts,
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
  addTearDown(() => AppConfig.instance = previousConfig ?? testConfig);
}

UserSchema testUserSchema({
  String? slug,
  String? name,
  String? profileAvatarSeed,
  String email = '',
}) {
  return UserSchema(
    slug: slug == null ? const Omittable.absent() : Omittable(slug),
    name: name == null ? const Omittable.absent() : Omittable(name),
    profileAvatarType: ProfileAvatarTypeEnum.td,
    circleCount: 0,
    isStaff: false,
    apiKey: null,
    profileAvatarSeed: profileAvatarSeed,
    profileImage: const Omittable.absent(),
    email: email,
    dateCreated: DateTime.utc(2024),
  );
}
