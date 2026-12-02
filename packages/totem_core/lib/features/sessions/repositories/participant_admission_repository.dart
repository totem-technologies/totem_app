import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/repository_utils.dart';

part 'participant_admission_repository.g.dart';

@riverpod
ParticipantAdmissionRepository participantAdmissionRepository(Ref ref) =>
    ParticipantAdmissionRepository(apiService: ref.watch(apiServiceProvider));

class ParticipantAdmissionRepository {
  const ParticipantAdmissionRepository({required this.apiService});

  final ClientApi apiService;

  Future<JoinResponse> rejoin({required String sessionSlug}) {
    return RepositoryUtils.handleApiCall<JoinResponse>(
      apiCall: () =>
          apiService.rooms.totemRoomsApiJoinRoom(sessionSlug: sessionSlug),
      operationName: 'join session',
      timeout: const Duration(seconds: 10),
      diagnostics: {'session_slug': sessionSlug},
    );
  }

  Future<AdmissionView> me({required String sessionSlug}) {
    return RepositoryUtils.handleApiCall<AdmissionView>(
      apiCall: () => apiService.rooms.totemRoomsApiGetMyAdmission(
        sessionSlug: sessionSlug,
      ),
      operationName: 'get my admission',
      timeout: const Duration(seconds: 15),
      diagnostics: {'session_slug': sessionSlug},
    );
  }
}
