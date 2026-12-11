import 'dart:async';
import 'dart:typed_data';

import 'package:checks/checks.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/repositories/auth_repository.dart';
import 'package:totem_core/core/api/api_client/models/token_response.dart';
import 'package:totem_core/core/config/consts.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/secure_storage.dart';

import '../../setup.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockSecureStorage extends Mock implements SecureStorage {}

class _RecordingAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  RequestOptions? get request => requests.isEmpty ? null : requests.last;
  DioException? failure;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (failure != null) throw failure!;
    return ResponseBody.fromString('{}', 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  setupAppConfig();
  silenceLogger();

  late _MockAuthRepository authRepository;
  late _MockSecureStorage secureStorage;
  late _RecordingAdapter adapter;
  late Dio dio;

  setUp(() {
    authRepository = _MockAuthRepository();
    secureStorage = _MockSecureStorage();
    adapter = _RecordingAdapter();
    dio = Dio(BaseOptions(baseUrl: 'https://test.example.com'))
      ..httpClientAdapter = adapter
      ..interceptors.add(
        AuthTokenInterceptor(
          secureStorage: secureStorage,
          authRepository: () => authRepository,
        ),
      );

    when(
      () => secureStorage.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => secureStorage.delete(key: any(named: 'key')),
    ).thenAnswer((_) async {});
    when(
      () => secureStorage.replaceCredentials(
        expectedRefreshToken: any(named: 'expectedRefreshToken'),
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
      ),
    ).thenAnswer((_) async => true);
    when(
      () => secureStorage.clearCredentials(
        expectedRefreshToken: any(named: 'expectedRefreshToken'),
      ),
    ).thenAnswer((_) async => true);
    when(
      () => secureStorage.hasRefreshToken(any()),
    ).thenAnswer((_) async => true);
    when(
      () => secureStorage.hasAccessToken(any()),
    ).thenAnswer((_) async => true);
    when(() => secureStorage.readCredentials()).thenAnswer(
      (_) async => (
        accessToken: await secureStorage.read(key: AppConsts.accessTokenKey),
        refreshToken: await secureStorage.read(key: AppConsts.refreshTokenKey),
      ),
    );
  });

  test(
    'builds the mobile API provider without resolving its auth repository',
    () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      check(container.read(apiServiceProvider)).isNotNull();
    },
  );

  test('refreshes expired credentials and persists rotated tokens', () async {
    when(
      () => secureStorage.read(key: AppConsts.accessTokenKey),
    ).thenAnswer((_) async => 'expired-access');
    when(
      () => secureStorage.read(key: AppConsts.refreshTokenKey),
    ).thenAnswer((_) async => 'refresh-1');
    when(
      () => authRepository.isAccessTokenExpired('expired-access'),
    ).thenReturn(true);
    when(() => authRepository.refreshAccessToken('refresh-1')).thenAnswer(
      (_) async => const TokenResponse(
        accessToken: 'access-2',
        refreshToken: 'refresh-2',
        expiresIn: 3600,
      ),
    );

    await dio.get<void>('/protected');

    check(adapter.request!.headers['Authorization']).equals('Bearer access-2');
    verify(
      () => secureStorage.replaceCredentials(
        expectedRefreshToken: 'refresh-1',
        accessToken: 'access-2',
        refreshToken: 'refresh-2',
      ),
    ).called(1);
  });

  test('shares one refresh across concurrent expired-token requests', () async {
    final bothReadAccess = Completer<void>();
    final completeRefresh = Completer<TokenResponse>();
    var accessReads = 0;
    when(() => secureStorage.read(key: AppConsts.accessTokenKey)).thenAnswer((
      _,
    ) async {
      if (++accessReads == 2) bothReadAccess.complete();
      return 'expired-access';
    });
    var refreshReads = 0;
    final bothReadRefresh = Completer<void>();
    when(() => secureStorage.read(key: AppConsts.refreshTokenKey)).thenAnswer((
      _,
    ) async {
      if (++refreshReads == 2) bothReadRefresh.complete();
      return 'refresh-1';
    });
    when(
      () => authRepository.isAccessTokenExpired('expired-access'),
    ).thenReturn(true);
    when(
      () => authRepository.refreshAccessToken('refresh-1'),
    ).thenAnswer((_) => completeRefresh.future);

    final first = dio.get<void>('/first');
    final second = dio.get<void>('/second');
    await bothReadAccess.future;
    await bothReadRefresh.future;
    completeRefresh.complete(
      const TokenResponse(
        accessToken: 'access-2',
        refreshToken: 'refresh-2',
        expiresIn: 3600,
      ),
    );
    await Future.wait([first, second]);

    check(adapter.requests.length).equals(2);
    check(
      adapter.requests[0].headers['Authorization'],
    ).equals('Bearer access-2');
    check(
      adapter.requests[1].headers['Authorization'],
    ).equals('Bearer access-2');
    verify(() => authRepository.refreshAccessToken('refresh-1')).called(1);
    verify(
      () => secureStorage.replaceCredentials(
        expectedRefreshToken: 'refresh-1',
        accessToken: 'access-2',
        refreshToken: 'refresh-2',
      ),
    ).called(1);
  });

  test(
    'rejects a refresh response after credentials change accounts',
    () async {
      when(
        () => secureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'expired-access');
      when(
        () => secureStorage.read(key: AppConsts.refreshTokenKey),
      ).thenAnswer((_) async => 'old-refresh');
      when(
        () => authRepository.isAccessTokenExpired('expired-access'),
      ).thenReturn(true);
      when(() => authRepository.refreshAccessToken('old-refresh')).thenAnswer(
        (_) async => const TokenResponse(
          accessToken: 'old-new-access',
          refreshToken: 'old-new-refresh',
          expiresIn: 3600,
        ),
      );
      when(
        () => secureStorage.replaceCredentials(
          expectedRefreshToken: 'old-refresh',
          accessToken: 'old-new-access',
          refreshToken: 'old-new-refresh',
        ),
      ).thenAnswer((_) async => false);

      await check(dio.get<void>('/old-account')).throws<DioException>();

      check(adapter.request).isNull();
    },
  );

  test(
    'old account refresh failure cannot clear switched account credentials',
    () async {
      final oldRefreshStarted = Completer<void>();
      final oldRefresh = Completer<TokenResponse>();
      var refreshReads = 0;
      when(
        () => secureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'expired-access');
      when(() => secureStorage.read(key: AppConsts.refreshTokenKey)).thenAnswer(
        (_) async => ++refreshReads == 1 ? 'old-refresh' : 'new-refresh',
      );
      when(() => authRepository.isAccessTokenExpired(any())).thenReturn(true);
      when(() => authRepository.refreshAccessToken('old-refresh')).thenAnswer((
        _,
      ) {
        oldRefreshStarted.complete();
        return oldRefresh.future;
      });
      when(() => authRepository.refreshAccessToken('new-refresh')).thenAnswer(
        (_) async => const TokenResponse(
          accessToken: 'new-access',
          refreshToken: 'new-refresh-2',
          expiresIn: 3600,
        ),
      );
      when(
        () => secureStorage.replaceCredentials(
          expectedRefreshToken: 'new-refresh',
          accessToken: 'new-access',
          refreshToken: 'new-refresh-2',
        ),
      ).thenAnswer((_) async => true);
      when(
        () =>
            secureStorage.clearCredentials(expectedRefreshToken: 'old-refresh'),
      ).thenAnswer((_) async => false);

      final oldRequest = dio.get<void>('/old-account');
      await oldRefreshStarted.future;
      await dio.get<void>('/new-account');
      check(
        adapter.request!.headers['Authorization'],
      ).equals('Bearer new-access');

      oldRefresh.completeError(
        DioException(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/auth/refresh'),
            statusCode: 401,
          ),
        ),
      );
      await check(oldRequest).throws<DioException>();

      verify(
        () =>
            secureStorage.clearCredentials(expectedRefreshToken: 'old-refresh'),
      ).called(1);
      verifyNever(() => secureStorage.delete(key: any(named: 'key')));
    },
  );

  test('rejects a non-expired token after an account switch', () async {
    when(
      () => secureStorage.read(key: AppConsts.accessTokenKey),
    ).thenAnswer((_) async => 'old-account-access');
    when(
      () => authRepository.isAccessTokenExpired('old-account-access'),
    ).thenReturn(false);
    when(
      () => secureStorage.hasAccessToken('old-account-access'),
    ).thenAnswer((_) async => false);

    await check(dio.get<void>('/old-account')).throws<DioException>();

    check(adapter.request).isNull();
  });

  test(
    'does not overwrite an authorization header supplied by the caller',
    () async {
      when(
        () => secureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'valid-access');
      when(
        () => secureStorage.read(key: AppConsts.refreshTokenKey),
      ).thenAnswer((_) async => null);
      when(
        () => authRepository.isAccessTokenExpired('valid-access'),
      ).thenReturn(false);

      await dio.get<void>(
        '/protected',
        options: Options(headers: {'Authorization': 'Bearer caller-token'}),
      );

      check(
        adapter.request!.headers['Authorization'],
      ).equals('Bearer caller-token');
    },
  );

  test(
    'keeps credentials when refresh fails because the network is unavailable',
    () async {
      when(
        () => secureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'expired-access');
      when(
        () => secureStorage.read(key: AppConsts.refreshTokenKey),
      ).thenAnswer((_) async => 'refresh-1');
      when(
        () => authRepository.isAccessTokenExpired('expired-access'),
      ).thenReturn(true);
      when(() => authRepository.refreshAccessToken('refresh-1')).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          type: DioExceptionType.connectionError,
        ),
      );
      adapter.failure = DioException(
        requestOptions: RequestOptions(path: '/protected'),
        type: DioExceptionType.connectionError,
      );

      await check(dio.get<void>('/protected')).throws<DioException>();

      verifyNever(() => secureStorage.delete(key: any(named: 'key')));
    },
  );

  test(
    'clears credentials when refresh is rejected as unauthenticated',
    () async {
      when(
        () => secureStorage.read(key: AppConsts.accessTokenKey),
      ).thenAnswer((_) async => 'expired-access');
      when(
        () => secureStorage.read(key: AppConsts.refreshTokenKey),
      ).thenAnswer((_) async => 'refresh-1');
      when(
        () => authRepository.isAccessTokenExpired('expired-access'),
      ).thenReturn(true);
      when(() => authRepository.refreshAccessToken('refresh-1')).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/auth/refresh'),
          type: DioExceptionType.badResponse,
          response: Response(
            requestOptions: RequestOptions(path: '/auth/refresh'),
            statusCode: 401,
          ),
        ),
      );

      DioException? error;
      try {
        await dio.get<void>('/protected');
      } on DioException catch (caught) {
        error = caught;
      }

      check(error).isNotNull();
      check(error!.error).isA<AppAuthException>();
      verify(
        () => secureStorage.clearCredentials(expectedRefreshToken: 'refresh-1'),
      ).called(1);
    },
  );
}
