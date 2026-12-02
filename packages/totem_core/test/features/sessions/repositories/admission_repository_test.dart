import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:degenerate_runtime/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/repositories/keeper_admission_repository.dart';
import 'package:totem_core/features/sessions/repositories/participant_admission_repository.dart';

void main() {
  test('participant admission reads current server state', () async {
    final client = RecordingClient(
      nextResponse: ApiResponse(
        statusCode: 200,
        body: '{"state":"waiting","request_id":"request-1"}',
      ),
    );
    final repository = ParticipantAdmissionRepository(
      apiService: ClientApi(ApiConfig(client: client)),
    );

    final result = await repository.me(sessionSlug: 'session');

    check(result.state).equals(AdmissionViewState.waiting);
    check(result.requestId.value).equals('request-1');
    check(client.requests.single.method).equals('GET');
    check(
      client.requests.single.path,
    ).equals('/api/mobile/protected/rooms/session/admission/me');
  });

  test(
    'keeper decision submits request IDs through the current endpoint',
    () async {
      final client = RecordingClient(
        nextResponse: ApiResponse(statusCode: 204, body: ''),
      );
      final repository = KeeperAdmissionRepository(
        apiService: ClientApi(ApiConfig(client: client)),
      );

      await repository.decide(
        sessionSlug: 'session',
        requestIds: ['request-1'],
        decision: AdmissionDecisionInputDecision.approve,
      );

      check(client.requests.single.method).equals('POST');
      check(
        client.requests.single.path,
      ).equals('/api/mobile/protected/rooms/session/admission/decision');
      final body =
          jsonDecode(client.requests.single.body! as String)
              as Map<String, dynamic>;
      check(body['request_ids'] as List<dynamic>).deepEquals(['request-1']);
      check(body['decision']).equals('approve');
    },
  );
}
