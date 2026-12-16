import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/auth_state_change_source.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';

import 'package:totem_test_support/fake_auth_controller.dart';

void main() {
  test(
    'emits configured state transitions to state and auth event stream',
    () async {
      final source = AuthStateChangeSource();
      final controller = FakeAuthController.withCallbacks(
        authStateChangeSource: source,
        onLogout: () async {},
      );
      final container = ProviderContainer(
        overrides: [authControllerProvider.overrideWith(() => controller)],
      );
      addTearDown(() async {
        container.dispose();
        await source.close();
      });

      container.read(authControllerProvider);
      final events = source.stream.take(2).toList();
      controller
        ..emit(AuthState.loading())
        ..emit(AuthState.unauthenticated());

      expect(await events, [AuthState.loading(), AuthState.unauthenticated()]);
      expect(
        container.read(authControllerProvider),
        AuthState.unauthenticated(),
      );
    },
  );

  test('runs configured operation callbacks and propagates errors', () async {
    var logoutCompleted = false;
    final controller = FakeAuthController.withCallbacks(
      onLogout: () async {
        logoutCompleted = true;
      },
      onCheckExistingAuth: () async => throw StateError('auth failed'),
      onDeleteAccount: () async {},
    );
    final container = ProviderContainer(
      overrides: [authControllerProvider.overrideWith(() => controller)],
    );
    final initialState = container.read(authControllerProvider);
    expect(initialState, AuthState.unauthenticated());
    addTearDown(container.dispose);

    await controller.logout();
    await controller.deleteAccount();
    expect(logoutCompleted, isTrue);
    await expectLater(controller.checkExistingAuth(), throwsStateError);
  });

  test('unconfigured operations fail explicitly', () async {
    final controller = FakeAuthController();

    await expectLater(controller.checkExistingAuth(), throwsUnimplementedError);
    await expectLater(controller.deleteAccount(), throwsUnimplementedError);
    await expectLater(controller.logout(), throwsUnimplementedError);
  });
}
