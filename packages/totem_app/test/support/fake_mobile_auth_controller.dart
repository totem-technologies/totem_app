import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:totem_app/features/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/auth_state_change_source.dart';

import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

final class FakeMobileAuthController extends MobileAuthController {
  FakeMobileAuthController({
    AuthState? initialState,
    this.authStateChangeSource,
    this._onRequestPin,
    this._onVerifyPin,
    this.onLogout,
    this.onDeleteAccount,
    this.onSyncUser,
  }) : initialState = initialState ?? AuthState.unauthenticated();

  final AuthState initialState;
  final AuthStateChangeSource? authStateChangeSource;
  AsyncValueSetter<String>? _onRequestPin;
  AsyncValueSetter<String>? _onVerifyPin;
  final AsyncCallback? onLogout;
  final AsyncCallback? onDeleteAccount;
  final ValueChanged<UserSchema>? onSyncUser;

  final syncUserCalls = <UserSchema>[];
  int _requestPinCalls = 0;
  int _verifyPinCalls = 0;

  int requestPinCallCount() => _requestPinCalls;
  int verifyPinCallCount() => _verifyPinCalls;

  void setRequestPinHandler(AsyncValueSetter<String> handler) =>
      _onRequestPin = handler;

  void setVerifyPinHandler(AsyncValueSetter<String> handler) =>
      _onVerifyPin = handler;

  @override
  AuthState build() => initialState;

  void emit(AuthState nextState) {
    state = nextState;
    authStateChangeSource?.add(nextState);
  }

  @override
  Future<void> requestPin(String email) async {
    _requestPinCalls++;
    await _onRequestPin?.call(email);
  }

  @override
  Future<void> verifyPin(String pin) async {
    _verifyPinCalls++;
    await _onVerifyPin?.call(pin);
  }

  @override
  void syncUser(UserSchema updatedUser) {
    syncUserCalls.add(updatedUser);
    onSyncUser?.call(updatedUser);
  }

  @override
  Future<void> checkExistingAuth() => throw UnimplementedError(
    'checkExistingAuth is not supported by this fake',
  );

  @override
  Future<void> deleteAccount() async =>
      onDeleteAccount?.call() ??
      Future.error(UnimplementedError('deleteAccount is not configured'));

  @override
  Future<void> logout() async =>
      onLogout?.call() ??
      Future.error(UnimplementedError('logout is not configured'));
}
