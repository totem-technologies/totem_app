import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/providers/compose_to_participants_provider.dart';

void main() {
  group('ComposeToParticipantsNotifier', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(_TestAuthController.new),
        ],
      );
    });

    tearDown(() => container.dispose());

    test('toggleRecipient adds and removes an id', () {
      final notifier = container.read(
        composeToParticipantsProvider('session-1').notifier,
      )..seedRecipients(['a', 'b', 'c']);
      check(
        container.read(composeToParticipantsProvider('session-1')).selected,
      ).deepEquals({'a', 'b', 'c'});

      notifier.toggleRecipient('b');
      check(
        container.read(composeToParticipantsProvider('session-1')).selected,
      ).deepEquals({'a', 'c'});

      notifier.toggleRecipient('b');
      check(
        container.read(composeToParticipantsProvider('session-1')).selected,
      ).deepEquals({'a', 'b', 'c'});
    });

    test('seedRecipients is a no-op after the first call', () {
      container.read(composeToParticipantsProvider('session-1').notifier)
        ..seedRecipients(['a', 'b'])
        ..toggleRecipient('a')
        ..seedRecipients(['a', 'b', 'c']);

      check(
        container.read(composeToParticipantsProvider('session-1')).selected,
      ).deepEquals({'b'});
    });

    test('families are isolated by session slug', () {
      container
          .read(composeToParticipantsProvider('session-a').notifier)
          .seedRecipients(['a']);
      container
          .read(composeToParticipantsProvider('session-b').notifier)
          .seedRecipients(['b']);

      check(
        container.read(composeToParticipantsProvider('session-a')).selected,
      ).deepEquals({'a'});
      check(
        container.read(composeToParticipantsProvider('session-b')).selected,
      ).deepEquals({'b'});
    });
  });
}

class _TestAuthController extends AuthController {
  @override
  AuthState build() => AuthState.unauthenticated();

  @override
  bool get isAuthenticated => false;

  @override
  UserSchema? get user => null;

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> logout() async {}
}
