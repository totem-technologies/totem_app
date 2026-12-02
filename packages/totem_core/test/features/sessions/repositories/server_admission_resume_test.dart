import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:degenerate_runtime/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';

void main() {
  ProviderContainer containerFor(RecordingClient client) => ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      apiServiceProvider.overrideWithValue(
        ClientApi(ApiConfig(client: client)),
      ),
    ],
  );

  ApiResponse joinResponse(String state) => ApiResponse(
    statusCode: 200,
    body: jsonEncode({
      'token': 'joined-token',
      'is_already_present': false,
      'admission': {'state': state, 'request_id': 'request-1'},
    }),
  );

  for (final state in ['not_waiting', 'waiting', 'admitted']) {
    test('accepts supported server admission state $state', () async {
      final client = RecordingClient(onRequest: (_) => joinResponse(state));
      final container = containerFor(client);
      addTearDown(container.dispose);

      final result = await container.read(
        sessionTokenProvider('session').future,
      );

      check(result.token).equals('joined-token');
      check(result.admission.state).equals(AdmissionViewState.fromJson(state));
      check(client.requests.single.method).equals('POST');
      check(
        client.requests.single.path,
      ).equals('/api/mobile/protected/rooms/session/join');
    });
  }

  for (final state in ['blocked', 'closed', 'future_state']) {
    test('rejects unsupported server admission state $state', () async {
      final client = RecordingClient(onRequest: (_) => joinResponse(state));
      final container = containerFor(client);
      addTearDown(container.dispose);

      await expectLater(
        container.read(sessionTokenProvider('session').future),
        throwsStateError,
      );
      check(client.requests).length.equals(1);
    });
  }
}
