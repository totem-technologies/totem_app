import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/auth/models/auth_state.dart';

final authStateChangeSourceProvider = Provider<AuthStateChangeSource>((ref) {
  final source = AuthStateChangeSource();
  ref.onDispose(() => unawaited(source.close()));
  return source;
});

class AuthStateChangeSource {
  final _controller = StreamController<AuthState>.broadcast();

  Stream<AuthState> get stream => _controller.stream;

  void add(AuthState state) => _controller.add(state);

  Future<void> close() => _controller.close();
}
