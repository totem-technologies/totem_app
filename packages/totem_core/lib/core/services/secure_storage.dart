import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:totem_core/core/config/consts.dart';
import 'package:totem_core/core/errors/error_handler.dart';

final secureStorageProvider = Provider<SecureStorage>((ref) {
  return SecureStorage();
}, name: 'Secure Storage Provider');

/// A wrapper service for flutter_secure_storage to handle secure credential
/// storage
class SecureStorage {
  /// Constructor with optional storage instance for testing
  SecureStorage([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );
  final FlutterSecureStorage _storage;
  Future<void> _credentialOperations = Future<void>.value();

  Future<T> _serializeCredentialOperation<T>(Future<T> Function() operation) {
    final result = _credentialOperations.then((_) => operation());
    _credentialOperations = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  /// Write a value securely
  Future<void> write({required String key, required String value}) {
    if (_isCredentialKey(key)) {
      return _serializeCredentialOperation(
        () => _write(key: key, value: value),
      );
    }
    return _write(key: key, value: value);
  }

  Future<void> _write({required String key, required String value}) async {
    try {
      await _storage.write(key: key, value: value);
    } on PlatformException catch (error, stackTrace) {
      // iOS keychain items written by older builds with different
      // attributes (e.g. accessibility) aren't matched by the plugin's
      // update query, so the write fails with errSecDuplicateItem
      // (-25299). Delete ignores those attributes, so remove the stale
      // item and retry once.
      try {
        await _storage.delete(key: key);
        await _storage.write(key: key, value: value);
      } catch (_) {
        ErrorHandler.logError(
          error,
          stackTrace: stackTrace,
          message: 'Error writing secure storage key: $key',
        );
      }
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Error writing secure storage key: $key',
      );
    }
  }

  Future<({String? accessToken, String? refreshToken})> readCredentials() =>
      _serializeCredentialOperation(
        () async => (
          accessToken: await _read(key: AppConsts.accessTokenKey),
          refreshToken: await _read(key: AppConsts.refreshTokenKey),
        ),
      );

  /// Read a value securely
  Future<String?> read({required String key}) {
    if (_isCredentialKey(key)) {
      return _serializeCredentialOperation(() => _read(key: key));
    }
    return _read(key: key);
  }

  Future<String?> _read({required String key}) async {
    try {
      return await _storage.read(key: key);
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Error reading secure storage key: $key',
      );
      return null;
    }
  }

  /// Delete a value
  Future<void> delete({required String key}) {
    if (_isCredentialKey(key)) {
      return _serializeCredentialOperation(() => _delete(key: key));
    }
    return _delete(key: key);
  }

  Future<void> _delete({required String key}) async {
    try {
      await _storage.delete(key: key);
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Error deleting secure storage key: $key',
      );
    }
  }

  Future<void> writeCredentials({
    required String accessToken,
    required String refreshToken,
  }) => _serializeCredentialOperation(() async {
    await _write(key: AppConsts.accessTokenKey, value: accessToken);
    await _write(key: AppConsts.refreshTokenKey, value: refreshToken);
  });

  /// Replaces rotated credentials only if the refresh credential is unchanged.
  /// This prevents a refresh completing after logout from restoring credentials.
  Future<bool> replaceCredentials({
    required String expectedRefreshToken,
    required String accessToken,
    required String refreshToken,
  }) => _serializeCredentialOperation(() async {
    if (await _read(key: AppConsts.refreshTokenKey) != expectedRefreshToken) {
      return false;
    }
    await _write(key: AppConsts.accessTokenKey, value: accessToken);
    await _write(key: AppConsts.refreshTokenKey, value: refreshToken);
    return true;
  });

  Future<void> deleteCredentials() => _serializeCredentialOperation(() async {
    await _delete(key: AppConsts.accessTokenKey);
    await _delete(key: AppConsts.refreshTokenKey);
  });

  Future<bool> clearCredentials({required String expectedRefreshToken}) =>
      _serializeCredentialOperation(() async {
        if (await _read(key: AppConsts.refreshTokenKey) !=
            expectedRefreshToken) {
          return false;
        }
        await _delete(key: AppConsts.accessTokenKey);
        await _delete(key: AppConsts.refreshTokenKey);
        return true;
      });

  Future<bool> hasRefreshToken(String refreshToken) =>
      _serializeCredentialOperation(
        () async => await _read(key: AppConsts.refreshTokenKey) == refreshToken,
      );

  Future<bool> hasAccessToken(String? accessToken) =>
      _serializeCredentialOperation(
        () async => await _read(key: AppConsts.accessTokenKey) == accessToken,
      );

  /// Delete all values
  Future<void> deleteAll() => _serializeCredentialOperation(() async {
    try {
      await _storage.deleteAll();
    } catch (error, stackTrace) {
      ErrorHandler.logError(
        error,
        stackTrace: stackTrace,
        message: 'Error deleting all secure storage keys',
      );
    }
  });

  /// Check if a key exists
  Future<bool> containsKey({required String key}) {
    return _storage.containsKey(key: key);
  }

  bool _isCredentialKey(String key) =>
      key == AppConsts.accessTokenKey || key == AppConsts.refreshTokenKey;
}
