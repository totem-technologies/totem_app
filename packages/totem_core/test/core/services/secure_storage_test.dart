import 'package:checks/checks.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/services/secure_storage.dart';

import '../../setup.dart';

class _MockFlutterSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  late _MockFlutterSecureStorage plugin;
  late SecureStorage storage;

  setUp(() {
    setupAppConfig();
    plugin = _MockFlutterSecureStorage();
    storage = SecureStorage(plugin);
  });

  test(
    'retries a platform write failure after deleting the stale value',
    () async {
      final failure = PlatformException(code: 'duplicate', message: 'exists');
      var writeAttempts = 0;
      when(() => plugin.write(key: 'token', value: 'secret')).thenAnswer((
        _,
      ) async {
        if (writeAttempts++ == 0) throw failure;
      });
      when(() => plugin.delete(key: 'token')).thenAnswer((_) async {});

      await storage.write(key: 'token', value: 'secret');

      verifyInOrder([
        () => plugin.write(key: 'token', value: 'secret'),
        () => plugin.delete(key: 'token'),
        () => plugin.write(key: 'token', value: 'secret'),
      ]);
    },
  );

  test('swallows unrecoverable write failures', () async {
    when(
      () => plugin.write(key: 'token', value: 'secret'),
    ).thenThrow(StateError('unavailable'));

    await storage.write(key: 'token', value: 'secret');

    verify(() => plugin.write(key: 'token', value: 'secret')).called(1);
  });

  test('returns null when reading fails', () async {
    when(() => plugin.read(key: 'token')).thenThrow(StateError('unavailable'));

    check(await storage.read(key: 'token')).isNull();
  });

  test('does not restore credentials after a queued logout clear', () async {
    when(() => plugin.delete(key: 'access_token')).thenAnswer((_) async {});
    when(() => plugin.delete(key: 'refresh_token')).thenAnswer((_) async {});
    when(() => plugin.read(key: 'refresh_token')).thenAnswer((_) async => null);
    when(
      () => plugin.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) async {});

    final logout = storage.deleteCredentials();
    final refresh = storage.replaceCredentials(
      expectedRefreshToken: 'refresh-1',
      accessToken: 'access-2',
      refreshToken: 'refresh-2',
    );

    await logout;
    check(await refresh).equals(false);
    verifyInOrder([
      () => plugin.delete(key: 'access_token'),
      () => plugin.delete(key: 'refresh_token'),
      () => plugin.read(key: 'refresh_token'),
    ]);
    verifyNever(() => plugin.write(key: 'access_token', value: 'access-2'));
  });

  test('serializes deleteAll before a credential replacement', () async {
    when(() => plugin.deleteAll()).thenAnswer((_) async {});
    when(() => plugin.read(key: 'refresh_token')).thenAnswer((_) async => null);
    when(
      () => plugin.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    ).thenAnswer((_) async {});

    final clear = storage.deleteAll();
    final replacement = storage.replaceCredentials(
      expectedRefreshToken: 'old-refresh',
      accessToken: 'old-access-2',
      refreshToken: 'old-refresh-2',
    );

    await clear;
    check(await replacement).equals(false);
    verifyNever(() => plugin.write(key: 'access_token', value: 'old-access-2'));
  });

  test('swallows delete and deleteAll failures', () async {
    when(
      () => plugin.delete(key: 'token'),
    ).thenThrow(StateError('unavailable'));
    when(() => plugin.deleteAll()).thenThrow(StateError('unavailable'));

    await storage.delete(key: 'token');
    await storage.deleteAll();

    verify(() => plugin.delete(key: 'token')).called(1);
    verify(() => plugin.deleteAll()).called(1);
  });
}
