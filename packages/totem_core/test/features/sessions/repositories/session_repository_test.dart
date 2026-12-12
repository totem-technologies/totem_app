import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';

class _RecordingApiClient implements ApiClient {
  _RecordingApiClient(this.respond);

  final Future<ApiResponse> Function(ApiRequest request) respond;
  final requests = <ApiRequest>[];

  @override
  Future<ApiResponse> send(ApiRequest request) {
    requests.add(request);
    return respond(request);
  }

  @override
  Future<StreamedApiResponse> sendStreaming(ApiRequest request) =>
      throw UnsupportedError('Streaming is not used by this test.');

  @override
  Uri get baseUrl => Uri.parse('https://test.example.com');

  @override
  Future<void> close() async {}
}

void main() {
  test('each explicit feedback submission sends one request', () async {
    final client = _RecordingApiClient(
      (_) async => ApiResponse(statusCode: 204, body: ''),
    );
    final container = ProviderContainer(
      overrides: [
        apiServiceProvider.overrideWithValue(
          ClientApi(ApiConfig(client: client)),
        ),
      ],
    );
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
    final client = _RecordingApiClient(
      (_) async => ApiResponse(statusCode: 500, body: ''),
    );
    final container = ProviderContainer(
      overrides: [
        apiServiceProvider.overrideWithValue(
          ClientApi(ApiConfig(client: client)),
        ),
      ],
    );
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
      final client = _RecordingApiClient(
        (_) async => ApiResponse(
          statusCode: 409,
          body: jsonEncode({'code': 'not_joinable', 'message': 'Not joinable'}),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          apiServiceProvider.overrideWithValue(
            ClientApi(ApiConfig(client: client)),
          ),
        ],
      );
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
