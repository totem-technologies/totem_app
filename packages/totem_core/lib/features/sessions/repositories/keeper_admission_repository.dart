import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/repository_utils.dart';

part 'keeper_admission_repository.g.dart';

@riverpod
KeeperAdmissionRepository keeperAdmissionRepository(Ref ref) =>
    KeeperAdmissionRepository(apiService: ref.watch(apiServiceProvider));

class KeeperAdmissionRepository {
  const KeeperAdmissionRepository({required this.apiService});

  final ClientApi apiService;

  Future<AdmissionSnapshot> snapshot({required String sessionSlug}) =>
      RepositoryUtils.handleApiCall<AdmissionSnapshot>(
        apiCall: () => apiService.rooms.totemRoomsApiGetAdmission(
          sessionSlug: sessionSlug,
        ),
        operationName: 'get Keeper admission',
        timeout: const Duration(seconds: 15),
        diagnostics: {'session_slug': sessionSlug},
      );

  Future<void> decide({
    required String sessionSlug,
    required List<String> requestIds,
    required AdmissionDecisionInputDecision decision,
  }) => RepositoryUtils.handleApiCall<void>(
    apiCall: () => apiService.rooms.totemRoomsApiDecide(
      sessionSlug: sessionSlug,
      body: AdmissionDecisionInput(requestIds: requestIds, decision: decision),
    ),
    operationName: 'decide admission',
    timeout: const Duration(seconds: 15),
    diagnostics: {'session_slug': sessionSlug},
  );

  Future<void> setApprovalRequired({
    required String sessionSlug,
    required bool approvalRequired,
  }) => RepositoryUtils.handleApiCall<void>(
    apiCall: () => apiService.rooms.totemRoomsApiUpdateSettings(
      sessionSlug: sessionSlug,
      approvalRequired: approvalRequired,
    ),
    operationName: 'update admission settings',
    timeout: const Duration(seconds: 15),
    diagnostics: {'session_slug': sessionSlug},
  );

  Future<void> cancel({
    required String sessionSlug,
    required String requestId,
  }) => RepositoryUtils.handleApiCall<void>(
    apiCall: () => apiService.rooms.totemRoomsApiCancel(
      sessionSlug: sessionSlug,
      requestId: requestId,
    ),
    operationName: 'cancel admission request',
    timeout: const Duration(seconds: 15),
    diagnostics: {'session_slug': sessionSlug},
  );

  Future<void> sync({required String sessionSlug, String? identity}) =>
      RepositoryUtils.handleApiCall<void>(
        apiCall: () => apiService.rooms.totemRoomsApiSync(
          sessionSlug: sessionSlug,
          identity: identity,
        ),
        operationName: 'sync admission',
        timeout: const Duration(seconds: 15),
        diagnostics: {'session_slug': sessionSlug},
      );
}
