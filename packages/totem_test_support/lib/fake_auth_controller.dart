import 'package:flutter/foundation.dart';
import 'package:totem_core/auth/auth_state_change_source.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';

final class FakeAuthController extends AuthController {
  FakeAuthController([AuthState? initialState])
    : initialState = initialState ?? AuthState.unauthenticated(),
      stateBuilder = null,
      authStateChangeSource = null,
      onCheckExistingAuth = null,
      onDeleteAccount = null,
      onLogout = null;

  FakeAuthController.withCallbacks({
    AuthState? initialState,
    this.authStateChangeSource,
    this.onCheckExistingAuth,
    this.onDeleteAccount,
    this.onLogout,
  }) : initialState = initialState ?? AuthState.unauthenticated(),
       stateBuilder = null;

  FakeAuthController.withStateBuilder(
    this.stateBuilder, {
    AuthState? initialState,
    this.authStateChangeSource,
    this.onCheckExistingAuth,
    this.onDeleteAccount,
    this.onLogout,
  }) : initialState = initialState ?? AuthState.unauthenticated();

  final AuthState initialState;
  final AuthState Function()? stateBuilder;
  final AuthStateChangeSource? authStateChangeSource;
  final AsyncCallback? onCheckExistingAuth;
  final AsyncCallback? onDeleteAccount;
  final AsyncCallback? onLogout;

  @override
  AuthState build() => stateBuilder?.call() ?? initialState;

  void emit(AuthState nextState) {
    state = nextState;
    authStateChangeSource?.add(nextState);
  }

  @override
  Future<void> checkExistingAuth() =>
      onCheckExistingAuth?.call() ??
      Future.error(UnimplementedError('checkExistingAuth is not configured'));

  @override
  Future<void> deleteAccount() =>
      onDeleteAccount?.call() ??
      Future.error(UnimplementedError('deleteAccount is not configured'));

  @override
  Future<void> logout() =>
      onLogout?.call() ??
      Future.error(UnimplementedError('logout is not configured'));
}
