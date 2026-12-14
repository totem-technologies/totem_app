import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';

class FakeAuthController extends AuthController {
  FakeAuthController(this.fakeState);

  final AuthState fakeState;

  @override
  AuthState build() {
    return fakeState;
  }

  @override
  Future<void> checkExistingAuth() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> logout() async {}
}
