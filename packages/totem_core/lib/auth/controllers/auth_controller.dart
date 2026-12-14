import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/auth/models/auth_state.dart';

final authControllerProvider = NotifierProvider<AuthController, AuthState>(() {
  throw UnimplementedError(
    'The AuthController provider must be overridden in the main application.',
  );
}, name: 'Auth Controller Provider');

abstract class AuthController extends Notifier<AuthState> {
  Future<void> logout();
  Future<void> deleteAccount();
  Future<void> checkExistingAuth();
}
