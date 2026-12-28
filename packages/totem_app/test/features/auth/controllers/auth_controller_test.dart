import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:checks/checks.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_app/features/auth/services/firebase_messaging_service.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/auth/repositories/auth_repository.dart';
import 'package:totem_core/auth/repositories/user_profile_repository.dart';

import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/core/config/app_config.dart';
import 'package:totem_core/core/config/consts.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/core/services/analytics_service.dart';
import 'package:totem_core/core/services/local_storage_service.dart';

import 'package:totem_core/core/services/cache_service.dart';

import 'package:totem_core/core/services/secure_storage.dart';

import 'auth_test_support.dart';

// --- Firebase Mock Configuration ---
void setupFirebaseMocks() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/firebase_core'),
        (MethodCall methodCall) async {
          if (methodCall.method == 'Firebase#initializeCore') {
            return [
              {
                'name': '[DEFAULT]',
                'options': {
                  'apiKey': '123',
                  'appId': '123',
                  'messagingSenderId': '123',
                  'projectId': '123',
                },
                'pluginConstants': {},
              },
            ];
          }
          if (methodCall.method == 'Firebase#initializeApp') {
            return {
              'name': methodCall.arguments['appName'] ?? '[DEFAULT]',
              'options': methodCall.arguments['options'],
              'pluginConstants': {},
            };
          }
          return null;
        },
      );

  // Mock messaging channel to prevent FCM crash during initialization
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/firebase_messaging'),
        (MethodCall methodCall) async => null,
      );
}

// --- Mocks ---
class MockAuthRepository extends Mock implements AuthRepository {}

class MockSecureStorage extends Mock implements SecureStorage {}

class MockFirebaseMessaging extends Mock implements FirebaseMessaging {}

class MockCacheService extends Mock implements CacheService {}

class MockMessageCache extends Mock implements MessageCache {}

void main() {
  late MockAuthRepository mockAuthRepository;
  late MockUserRepository mockUserRepository;
  late MockSecureStorage mockSecureStorage;
  late MockAnalyticsService mockAnalyticsService;
  late MockFirebaseMessaging mockFirebaseMessaging;
  late MockLocalStorageService mockLocalStorageService;
  late MockCacheService mockCacheService;
  late MockMessageCache mockMessageCache;
  late ProviderContainer container;
  late StreamController<String> registrations;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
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
    registerFallbackValue(testUserSchema());

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          (MethodCall methodCall) async => ['wifi'],
        );

    setupFirebaseMocks();
    try {
      await Firebase.initializeApp();
    } catch (_) {}
  });

  setUp(() async {
    mockAuthRepository = MockAuthRepository();
    mockUserRepository = MockUserRepository();
    mockSecureStorage = MockSecureStorage();
    mockAnalyticsService = MockAnalyticsService();
    mockFirebaseMessaging = MockFirebaseMessaging();
    registrations = StreamController<String>.broadcast(sync: true);
    when(
      () => mockFirebaseMessaging.onRegistered,
    ).thenAnswer((_) => registrations.stream);
    when(
      () => mockFirebaseMessaging.register(vapidKey: null),
    ).thenAnswer((_) async {});
    when(() => mockFirebaseMessaging.unregister()).thenAnswer((_) async {});
    mockLocalStorageService = MockLocalStorageService();
    mockCacheService = MockCacheService();
    mockMessageCache = MockMessageCache();
    when(() => mockMessageCache.clearAccount(any())).thenAnswer((_) async {});

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          (MethodCall methodCall) async => ['wifi'],
        );
    when(
      () => mockSecureStorage.read(key: AppConsts.accessTokenKey),
    ).thenAnswer((_) async => null);
    when(() => mockLocalStorageService.getUser()).thenAnswer((_) async => null);

    container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(() => MobileAuthController()),
        authRepositoryProvider.overrideWithValue(mockAuthRepository),
        userRepositoryProvider.overrideWithValue(mockUserRepository),
        secureStorageProvider.overrideWithValue(mockSecureStorage),
        analyticsProvider.overrideWithValue(mockAnalyticsService),
        firebaseMessagingServiceProvider.overrideWith((ref) {
          final service = FirebaseMessagingService(
            authRepository: mockAuthRepository,
            messaging: mockFirebaseMessaging,
            vapidKey: null,
          );
          ref.onDispose(() => unawaited(service.dispose()));
          return service;
        }),
        localStorageServiceProvider.overrideWithValue(mockLocalStorageService),
        cacheServiceProvider.overrideWithValue(mockCacheService),
        messageCacheProvider.overrideWithValue(mockMessageCache),
      ],
    );

    await container.read(mobileAuthControllerProvider).checkExistingAuth();
  });

  tearDown(() {
    container.dispose();
    registrations.close();
  });

  MobileAuthController getController() =>
      container.read(mobileAuthControllerProvider);

  AuthState getState() => container.read(authControllerProvider);

  void setConnectivity(List<String> results) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          (MethodCall methodCall) async => results,
        );
  }

  Future<void> stubAuthenticatedUser({
    required UserSchema user,
    String email = 'test@example.com',
    String accessToken = 'access',
    String refreshToken = 'refresh',
  }) async {
    when(
      () => mockAuthRepository.requestPin(email, false),
    ).thenAnswer((_) async => MessageResponse(message: 'OK'));
    when(() => mockAuthRepository.verifyPin(email, '123456')).thenAnswer(
      (_) async => TokenResponse(
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresIn: 3600,
      ),
    );
    when(
      () => mockSecureStorage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) async {});
    when(() => mockUserRepository.currentUser).thenAnswer((_) async => user);
    when(() => mockAnalyticsService.setUserId(any())).thenAnswer((_) async {});
    when(
      () => mockAnalyticsService.logLogin(method: any(named: 'method')),
    ).thenReturn(null);
    when(
      () => mockAnalyticsService.logEvent(
        any(),
        parameters: any(named: 'parameters'),
      ),
    ).thenReturn(null);

    await getController().requestPin(email);
    await getController().verifyPin('123456');
  }

  group('MobileAuthController - existing authentication', () {
    test('restores and revalidates an online cached session', () async {
      final cachedUser = testUserSchema(
        slug: 'cached-user',
        name: 'Cached User',
        email: 'cached@example.com',
      );
      final refreshedUser = testUserSchema(
        slug: 'cached-user',
        name: 'Refreshed User',
        email: 'cached@example.com',
      );

      when(
        () => mockSecureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'valid-access-token');
      when(
        () => mockLocalStorageService.getUser(),
      ).thenAnswer((_) async => cachedUser);
      when(
        () => mockUserRepository.currentUser,
      ).thenAnswer((_) async => refreshedUser);
      when(
        () => mockLocalStorageService.saveUser(refreshedUser),
      ).thenAnswer((_) async {});
      when(
        () => mockAnalyticsService.setUserId(refreshedUser),
      ).thenAnswer((_) async {});

      await getController().checkExistingAuth();

      check(getState().status).equals(AuthStatus.authenticated);
      check(getState().user).equals(refreshedUser);
      verify(() => mockLocalStorageService.saveUser(refreshedUser)).called(1);
      verify(() => mockUserRepository.currentUser).called(1);
    });

    test('keeps a cached session available while offline', () async {
      final cachedUser = testUserSchema(
        slug: 'offline-user',
        name: 'Offline User',
      );
      setConnectivity(['none']);
      when(
        () => mockSecureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'cached-access-token');
      when(
        () => mockLocalStorageService.getUser(),
      ).thenAnswer((_) async => cachedUser);

      await getController().checkExistingAuth();

      check(getState().status).equals(AuthStatus.authenticated);
      check(getState().user).equals(cachedUser);
      verifyNever(() => mockUserRepository.currentUser);
    });

    test(
      'preserves a cached session when online validation has a network error',
      () async {
        final cachedUser = testUserSchema(
          slug: 'cached-user',
          name: 'Cached User',
        );
        setConnectivity(['wifi']);
        when(
          () => mockSecureStorage.read(key: AppConsts.accessTokenKey),
        ).thenAnswer((_) async => 'cached-access-token');
        when(
          () => mockLocalStorageService.getUser(),
        ).thenAnswer((_) async => cachedUser);
        when(
          () => mockUserRepository.currentUser,
        ).thenThrow(AppNetworkException.noConnection());

        await getController().checkExistingAuth();

        check(getState().status).equals(AuthStatus.authenticated);
        check(getState().user).equals(cachedUser);
        verifyNever(() => mockSecureStorage.delete(key: any(named: 'key')));
        verifyNever(() => mockLocalStorageService.clearUser());
        verifyNever(() => mockCacheService.clearCache());
      },
    );

    test('clears local authentication when online validation fails', () async {
      setConnectivity(['wifi']);
      when(
        () => mockSecureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'invalid-access-token');
      when(
        () => mockLocalStorageService.getUser(),
      ).thenAnswer((_) async => null);
      when(
        () => mockUserRepository.currentUser,
      ).thenThrow(Exception('unauthorized'));
      when(
        () => mockSecureStorage.delete(key: any(named: 'key')),
      ).thenAnswer((_) async {});
      when(() => mockLocalStorageService.clearUser()).thenAnswer((_) async {});
      when(() => mockCacheService.clearCache()).thenAnswer((_) async {});

      await getController().checkExistingAuth();

      check(getState().status).equals(AuthStatus.unauthenticated);
      verify(
        () => mockSecureStorage.delete(key: AppConsts.accessTokenKey),
      ).called(1);
      verify(
        () => mockSecureStorage.delete(key: AppConsts.refreshTokenKey),
      ).called(1);
      verify(() => mockLocalStorageService.clearUser()).called(1);
      verify(() => mockCacheService.clearCache()).called(1);
    });
  });

  group('MobileAuthController - requestPin', () {
    test('successfully requests PIN and updates state', () async {
      final email = 'test@example.com';
      when(
        () => mockAuthRepository.requestPin(email, false),
      ).thenAnswer((_) async => MessageResponse(message: 'Success'));
      when(
        () => mockAnalyticsService.logEvent(
          any(),
          parameters: any(named: 'parameters'),
        ),
      ).thenReturn(null);

      await getController().requestPin(email);

      check(getState().status).equals(AuthStatus.awaitingVerification);
      check(getState().email).equals(email);
      verify(() => mockAuthRepository.requestPin(email, false)).called(1);
      verify(
        () => mockAnalyticsService.logEvent(
          'pin_requested',
          parameters: {'email': email},
        ),
      ).called(1);
    });
  });

  group('MobileAuthController - verifyPin', () {
    test('aborts if no email is in current state', () async {
      await getController().verifyPin('123456');
      check(getState().status).equals(AuthStatus.error);
    });

    test(
      'successfully verifies PIN, stores tokens, and authenticates',
      () async {
        final email = 'test@example.com';
        final pin = '123456';
        final mockUser = testUserSchema(slug: '1', name: 'John', email: email);
        final mockTokenResponse = TokenResponse(
          accessToken: 'access',
          refreshToken: 'refresh',
          expiresIn: 3600,
        );

        when(
          () => mockAuthRepository.requestPin(email, false),
        ).thenAnswer((_) async => MessageResponse(message: 'OK'));
        when(
          () => mockAnalyticsService.logEvent(
            any(),
            parameters: any(named: 'parameters'),
          ),
        ).thenReturn(null);
        await getController().requestPin(email);

        when(
          () => mockAuthRepository.verifyPin(email, pin),
        ).thenAnswer((_) async => mockTokenResponse);
        when(
          () => mockSecureStorage.write(
            key: any(named: 'key'),
            value: any(named: 'value'),
          ),
        ).thenAnswer((_) async {});
        when(
          () => mockUserRepository.currentUser,
        ).thenAnswer((_) async => mockUser);
        when(
          () => mockAnalyticsService.setUserId(mockUser),
        ).thenAnswer((_) async {});
        when(
          () => mockAnalyticsService.logLogin(method: 'pin'),
        ).thenReturn(null);

        await getController().verifyPin(pin);

        check(getState().status).equals(AuthStatus.authenticated);
        check(getState().user).equals(mockUser);
        check(getController().isAuthenticated).equals(true);

        verify(() => mockAuthRepository.verifyPin(email, pin)).called(1);
        verify(
          () => mockSecureStorage.write(
            key: AppConsts.accessTokenKey,
            value: 'access',
          ),
        ).called(1);
        verify(
          () => mockSecureStorage.write(
            key: AppConsts.refreshTokenKey,
            value: 'refresh',
          ),
        ).called(1);
        verify(() => mockUserRepository.currentUser).called(1);
      },
    );
  });

  group('MobileAuthController - logout & deleteAccount', () {
    Future<void> authenticateUser() => stubAuthenticatedUser(
      user: testUserSchema(slug: '1', name: 'John'),
    );

    test('logout invalidates an in-flight cached session validation', () async {
      final user = testUserSchema(slug: '1', name: 'John');
      final validationStarted = Completer<void>();
      final validation = Completer<UserSchema>();
      final cacheClearStarted = Completer<void>();
      final cacheClear = Completer<void>();
      when(
        () => mockSecureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'access');
      when(
        () => mockLocalStorageService.getUser(),
      ).thenAnswer((_) async => user);
      when(() => mockUserRepository.currentUser).thenAnswer((_) {
        validationStarted.complete();
        return validation.future;
      });
      when(
        () => mockSecureStorage.read(key: AppConsts.refreshTokenKey),
      ).thenAnswer((_) async => null);
      when(
        () => mockSecureStorage.delete(key: any(named: 'key')),
      ).thenAnswer((_) async {});
      when(() => mockLocalStorageService.clearUser()).thenAnswer((_) async {});
      when(() => mockCacheService.clearCache()).thenAnswer((_) async {});
      when(() => mockMessageCache.clearAccount('1')).thenAnswer((_) {
        cacheClearStarted.complete();
        return cacheClear.future;
      });
      when(() => mockAnalyticsService.logLogout()).thenAnswer((_) async {});

      final checkAuth = getController().checkExistingAuth();
      await validationStarted.future;
      final logout = getController().logout();
      await cacheClearStarted.future;
      check(getState().status).equals(AuthStatus.unauthenticated);
      cacheClear.complete();
      await logout;
      validation.complete(user);
      await checkAuth;

      check(getState().status).equals(AuthStatus.unauthenticated);
      verifyNever(() => mockLocalStorageService.saveUser(any()));
      verifyNever(() => mockFirebaseMessaging.register(vapidKey: null));
    });

    test('logout waits for registration before unregistering', () async {
      final registrationStarted = Completer<void>();
      final registration = Completer<void>();
      when(() => mockFirebaseMessaging.register(vapidKey: null)).thenAnswer((
        _,
      ) {
        registrationStarted.complete();
        return registration.future;
      });
      when(
        () => mockSecureStorage.read(key: AppConsts.refreshTokenKey),
      ).thenAnswer((_) async => null);
      when(
        () => mockSecureStorage.delete(key: any(named: 'key')),
      ).thenAnswer((_) async {});
      when(() => mockLocalStorageService.clearUser()).thenAnswer((_) async {});
      when(() => mockCacheService.clearCache()).thenAnswer((_) async {});
      when(() => mockAnalyticsService.logLogout()).thenAnswer((_) async {});

      await authenticateUser();
      await registrationStarted.future;
      final logout = getController().logout();
      verifyNever(() => mockFirebaseMessaging.unregister());
      registration.complete();
      await logout;
      verify(() => mockFirebaseMessaging.unregister()).called(1);
      check(getState().status).equals(AuthStatus.unauthenticated);
    });

    test('detaching ignores later FID events', () async {
      final service = FirebaseMessagingService(
        authRepository: mockAuthRepository,
        messaging: mockFirebaseMessaging,
        vapidKey: null,
      );
      service.start(isAuthenticated: () => true);
      service.beginSession();
      await service.detach();

      registrations.add('detached-fid');

      verifyNever(() => mockAuthRepository.registerFid(any()));
      await service.dispose();
    });

    test('duplicate FID events register only once', () async {
      final registrationStarted = Completer<void>();
      final registration = Completer<void>();
      when(() => mockAuthRepository.registerFid('fid')).thenAnswer((_) {
        registrationStarted.complete();
        return registration.future;
      });

      await authenticateUser();
      registrations.add('fid');
      await registrationStarted.future;
      registrations.add('fid');
      verify(() => mockAuthRepository.registerFid('fid')).called(1);

      registration.complete();
    });

    test(
      'registration events update the backend and logout removes the identifier before credentials',
      () async {
        final updateStarted = Completer<void>();
        final updateFinished = Completer<void>();
        when(() => mockAuthRepository.registerFid('fid')).thenAnswer((_) {
          updateStarted.complete();
          return updateFinished.future;
        });
        when(
          () => mockAuthRepository.unregisterFid('fid'),
        ).thenAnswer((_) async {});
        await authenticateUser();
        verify(() => mockFirebaseMessaging.register(vapidKey: null)).called(1);
        registrations.add('fid');
        await updateStarted.future;
        verifyNever(() => mockFirebaseMessaging.register(vapidKey: null));
        when(
          () => mockSecureStorage.read(key: AppConsts.refreshTokenKey),
        ).thenAnswer((_) async => null);
        when(
          () => mockSecureStorage.delete(key: any(named: 'key')),
        ).thenAnswer((_) async {});
        when(
          () => mockLocalStorageService.clearUser(),
        ).thenAnswer((_) async {});
        when(() => mockCacheService.clearCache()).thenAnswer((_) async {});
        when(() => mockAnalyticsService.logLogout()).thenAnswer((_) async {});
        final logout = getController().logout();
        registrations.add('late-fid');
        verifyNever(() => mockAuthRepository.unregisterFid(any()));
        updateFinished.complete();
        await logout;
        verifyInOrder([
          () => mockAuthRepository.unregisterFid('fid'),
          () => mockFirebaseMessaging.unregister(),
          () => mockSecureStorage.delete(key: AppConsts.accessTokenKey),
        ]);
        verifyNever(() => mockAuthRepository.registerFid('late-fid'));
        verifyNever(() => mockFirebaseMessaging.register(vapidKey: null));
        check(getState().status).equals(AuthStatus.unauthenticated);
      },
    );

    test(
      'failed FID registration is not treated as a registered installation',
      () async {
        final registrationStarted = Completer<void>();
        when(() => mockAuthRepository.registerFid('fid')).thenAnswer((_) {
          registrationStarted.complete();
          return Future<void>.error(StateError('registration failed'));
        });
        when(
          () => mockSecureStorage.read(key: AppConsts.refreshTokenKey),
        ).thenAnswer((_) async => null);
        when(
          () => mockSecureStorage.delete(key: any(named: 'key')),
        ).thenAnswer((_) async {});
        when(
          () => mockLocalStorageService.clearUser(),
        ).thenAnswer((_) async {});
        when(() => mockCacheService.clearCache()).thenAnswer((_) async {});
        when(() => mockAnalyticsService.logLogout()).thenAnswer((_) async {});

        await authenticateUser();
        registrations.add('fid');
        await registrationStarted.future;
        await getController().logout();

        verify(() => mockAuthRepository.registerFid('fid')).called(1);
        verifyNever(() => mockAuthRepository.unregisterFid(any()));
        check(getState().status).equals(AuthStatus.unauthenticated);
      },
    );

    test(
      'registration failure does not prevent authentication or logout',
      () async {
        when(
          () => mockFirebaseMessaging.register(vapidKey: null),
        ).thenThrow(UnsupportedError('unsupported'));
        when(
          () => mockFirebaseMessaging.unregister(),
        ).thenThrow(UnsupportedError('unsupported'));
        await authenticateUser();
        check(getState().status).equals(AuthStatus.authenticated);
        when(
          () => mockSecureStorage.read(key: AppConsts.refreshTokenKey),
        ).thenAnswer((_) async => null);
        when(
          () => mockSecureStorage.delete(key: any(named: 'key')),
        ).thenAnswer((_) async {});
        when(
          () => mockLocalStorageService.clearUser(),
        ).thenAnswer((_) async {});
        when(() => mockCacheService.clearCache()).thenAnswer((_) async {});
        when(() => mockAnalyticsService.logLogout()).thenAnswer((_) async {});
        await getController().logout();
        check(getState().status).equals(AuthStatus.unauthenticated);
      },
    );

    test(
      'auth rejection clears message cache for the invalidated account',
      () async {
        final user = testUserSchema(slug: 'account-1', name: 'John');
        when(
          () => mockSecureStorage.read(key: AppConsts.accessTokenKey),
        ).thenAnswer((_) async => 'access');
        when(
          () => mockLocalStorageService.getUser(),
        ).thenAnswer((_) async => user);
        when(
          () => mockUserRepository.currentUser,
        ).thenThrow(AppAuthException.unauthenticated());
        when(
          () => mockSecureStorage.delete(key: any(named: 'key')),
        ).thenAnswer((_) async {});
        when(
          () => mockLocalStorageService.clearUser(),
        ).thenAnswer((_) async {});
        when(() => mockCacheService.clearCache()).thenAnswer((_) async {});

        await getController().checkExistingAuth();

        check(getState().status).equals(AuthStatus.unauthenticated);
        verify(() => mockMessageCache.clearAccount('account-1')).called(1);
      },
    );

    test('logout successfully clears tokens and resets state', () async {
      await authenticateUser();

      when(
        () => mockSecureStorage.read(key: AppConsts.refreshTokenKey),
      ).thenAnswer((_) async => 'refresh_token');
      when(
        () => mockSecureStorage.delete(key: any(named: 'key')),
      ).thenAnswer((_) async {});
      when(() => mockLocalStorageService.clearUser()).thenAnswer((_) async {});
      when(() => mockCacheService.clearCache()).thenAnswer((_) async {});
      when(
        () => mockAuthRepository.logout('refresh_token'),
      ).thenAnswer((_) async => MessageResponse(message: 'OK'));

      when(() => mockAnalyticsService.logLogout()).thenAnswer((_) async {});

      await getController().logout();

      check(getState().status).equals(AuthStatus.unauthenticated);
      check(getController().isAuthenticated).equals(false);
      verify(() => mockAuthRepository.logout('refresh_token')).called(1);
      verify(
        () => mockSecureStorage.delete(key: AppConsts.accessTokenKey),
      ).called(1);
      verify(() => mockLocalStorageService.clearUser()).called(1);
      verify(() => mockMessageCache.clearAccount('1')).called(1);
    });

    test('deleteAccount successfully deletes user and resets state', () async {
      await authenticateUser();

      when(() => mockUserRepository.deleteAccount()).thenAnswer((_) async {});

      when(
        () => mockAnalyticsService.logAccountDeleted(),
      ).thenAnswer((_) async {});
      when(
        () => mockSecureStorage.delete(key: any(named: 'key')),
      ).thenAnswer((_) async {});
      when(() => mockSecureStorage.deleteAll()).thenAnswer((_) async {});
      when(() => mockLocalStorageService.clearUser()).thenAnswer((_) async {});
      when(() => mockCacheService.clearCache()).thenAnswer((_) async {});

      await getController().deleteAccount();

      check(getState().status).equals(AuthStatus.unauthenticated);
      verify(() => mockUserRepository.deleteAccount()).called(1);
      verify(() => mockAnalyticsService.logAccountDeleted()).called(1);
      verify(() => mockSecureStorage.deleteAll()).called(1);
    });
  });

  group('MobileAuthController - syncUser', () {
    test('syncUser updates user object if authenticated', () async {
      final initialUser = testUserSchema(slug: '1', name: 'John');
      final updatedUser = testUserSchema(slug: '1', name: 'John Doe');

      await stubAuthenticatedUser(
        user: initialUser,
        accessToken: 'a',
        refreshToken: 'r',
      );

      check(getState().user?.name.value).equals('John');

      getController().syncUser(updatedUser);

      check(getState().status).equals(AuthStatus.authenticated);
      check(getState().user?.name.value).equals('John Doe');
    });

    test('syncUser does nothing if not authenticated', () {
      final updatedUser = testUserSchema(slug: '1', name: 'John Doe');

      getController().syncUser(updatedUser);

      check(getState().status).equals(AuthStatus.unauthenticated);
      check(getState().user).isNull();
    });
  });
}
