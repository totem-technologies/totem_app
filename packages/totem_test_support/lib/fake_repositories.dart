import 'package:totem_core/core/api/api_client/models/join_response.dart';
import 'package:totem_core/core/repositories/space_repository.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';

class FakeSpaceRepository extends SpaceRepository {
  FakeSpaceRepository({required this.confirm});

  final Future<bool> Function(String slug) confirm;

  @override
  void build() {}

  @override
  Future<bool> confirmRsvp(String sessionSlug) => confirm(sessionSlug);
}

class FakeSessionRepository extends SessionRepository {
  FakeSessionRepository(super.ref, {required this.join});

  final Future<JoinResponse> Function(String slug) join;

  @override
  Future<JoinResponse> joinSession(String slug) => join(slug);
}
