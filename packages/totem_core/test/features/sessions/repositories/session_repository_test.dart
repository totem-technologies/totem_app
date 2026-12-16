import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';

import '../../../support/recording_api_client.dart';

ProviderContainer _containerFor(RecordingApiClient client) => ProviderContainer(
  overrides: [
    apiServiceProvider.overrideWithValue(ClientApi(ApiConfig(client: client))),
  ],
);

void main() {
  test('each explicit feedback submission sends one request', () async {
    final client = RecordingApiClient(
      (_) async => ApiResponse(statusCode: 204, body: ''),
    );
    final container = _containerFor(client);
    addTearDown(container.dispose);

    final repository = container.read(sessionRepositoryProvider);
    await repository.sendFeedback('session', SessionFeedbackOptions.up);
    await repository.sendFeedback('session', SessionFeedbackOptions.up);

    check(client.requests).length.equals(2);
    check(
      client.requests.map((request) => request.method),
    ).deepEquals(['POST', 'POST']);
  });

  test('a failed feedback request is not retried automatically', () async {
    final client = RecordingApiClient(
      (_) async => ApiResponse(statusCode: 500, body: ''),
    );
    final container = _containerFor(client);
    addTearDown(container.dispose);

    final repository = container.read(sessionRepositoryProvider);
    for (var submission = 0; submission < 2; submission++) {
      Object? failure;
      try {
        await repository.sendFeedback('session', SessionFeedbackOptions.down);
      } catch (error) {
        failure = error;
      }
      check(failure).isNotNull();
    }

    check(client.requests).length.equals(2);
  });

  test(
    'a terminal room conflict is not retried as a state transition',
    () async {
      final client = RecordingApiClient(
        (_) async => ApiResponse(
          statusCode: 409,
          body: jsonEncode({'code': 'not_joinable', 'message': 'Not joinable'}),
        ),
      );
      final container = _containerFor(client);
      addTearDown(container.dispose);

      final repository = container.read(sessionRepositoryProvider);
      Object? failure;
      try {
        await repository.acceptTotem('session', 1);
      } catch (error) {
        failure = error;
      }

      check(failure).isNotNull();
      check(client.requests).length.equals(1);
    },
  );
}
