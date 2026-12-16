import 'package:mocktail/mocktail.dart';
import 'package:totem_core/auth/repositories/auth_repository.dart';
import 'package:totem_core/core/services/secure_storage.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockSecureStorage extends Mock implements SecureStorage {}
