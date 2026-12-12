import 'dart:async';

import 'package:checks/checks.dart';
import 'package:degenerate_dio/degenerate_dio.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/auth/repositories/user_profile_repository.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_web/auth/controllers/auth_controller.dart';

class _DeferredUserRepository extends UserRepository {
  _DeferredUserRepository(this.currentUserCompleter)
    : super(
        apiService: ClientApi(
          ApiConfig(
            client: DioApiClient(
              baseUrl: Uri.parse('https://example.org'),
              inner: Dio(),
            ),
          ),
        ),
      );

  final Completer<UserSchema> currentUserCompleter;
  bool currentUserRequested = false;

  @override
  Future<UserSchema> get currentUser {
    currentUserRequested = true;
    return currentUserCompleter.future;
  }
}

final _user = UserSchema(
  profileAvatarType: ProfileAvatarTypeEnum.td,
  circleCount: 0,
  email: 'test@totem.org',
  dateCreated: DateTime(2024),
);

void main() {
  test(
    'logout waits for pending auth validation before clearing local auth',
    () async {
      final currentUserCompleter = Completer<UserSchema>();
      final repository = _DeferredUserRepository(currentUserCompleter);
      final container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(WebAuthController.new),
          userRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(authControllerProvider.notifier);
      check(repository.currentUserRequested).isTrue();

      var logoutCompleted = false;
      final logout = controller.logout().then((_) => logoutCompleted = true);
      check(logoutCompleted).isFalse();
      await controller.checkExistingAuth();
      check(logoutCompleted).isFalse();

      currentUserCompleter.complete(_user);
      await logout;

      check(
        container.read(authControllerProvider).status,
      ).equals(AuthStatus.unauthenticated);
      check(container.read(authControllerProvider).user).isNull();
    },
  );

  test('logout completes when pending auth validation fails', () async {
    final currentUserCompleter = Completer<UserSchema>();
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(WebAuthController.new),
        userRepositoryProvider.overrideWithValue(
          _DeferredUserRepository(currentUserCompleter),
        ),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(authControllerProvider.notifier);
    final logout = controller.logout();
    currentUserCompleter.completeError(Exception('validation failed'));

    await logout;

    check(
      container.read(authControllerProvider).status,
    ).equals(AuthStatus.unauthenticated);
  });
}
