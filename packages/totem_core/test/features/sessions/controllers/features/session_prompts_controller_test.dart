import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/sessions/controllers/features/session_prompts_controller.dart';

class _PromptApiClient implements ApiClient {
  _PromptApiClient(this.onRequest);

  final Future<ApiResponse> Function(ApiRequest request) onRequest;
  final requests = <ApiRequest>[];

  @override
  Future<ApiResponse> send(ApiRequest request) {
    requests.add(request);
    return onRequest(request);
  }

  @override
  Future<StreamedApiResponse> sendStreaming(ApiRequest request) {
    throw UnsupportedError('Streaming is not used by this test.');
  }

  @override
  Uri get baseUrl => Uri.parse('https://test.example.com');

  @override
  Future<void> close() async {}
}

ProviderContainer _containerFor(_PromptApiClient client) => ProviderContainer(
  overrides: [
    apiServiceProvider.overrideWithValue(ClientApi(ApiConfig(client: client))),
  ],
);

ApiResponse _promptsResponse(int revision, String prompt) => ApiResponse(
  statusCode: 200,
  body: jsonEncode({
    'revision': revision,
    'prompts': [
      {
        'id': 1,
        'prompt': prompt,
        'position': 0,
        'consumed_round_numbers': <int>[],
      },
    ],
  }),
);

Future<void> _flushMicrotasks() async {
  await Future<void>.microtask(() {});
  await Future<void>.microtask(() {});
  await Future<void>.microtask(() {});
}

Future<SessionPromptsState> _runMutationFailure(int statusCode) async {
  final firstGetStarted = Completer<void>();
  var getCount = 0;
  final client = _PromptApiClient((request) {
    if (request.method == 'GET') {
      getCount++;
      if (getCount == 1) firstGetStarted.complete();
      return Future.syncValue(
        _promptsResponse(getCount, 'Confirmed $getCount'),
      );
    }
    return Future.syncValue(ApiResponse(statusCode: statusCode, body: ''));
  });
  final container = ProviderContainer(
    overrides: [
      apiServiceProvider.overrideWithValue(
        ClientApi(ApiConfig(client: client)),
      ),
    ],
  );

  final controller = container.read(
    sessionPromptsControllerProvider('test-session').notifier,
  );
  await firstGetStarted.future;
  await _flushMicrotasks();
  await controller.editPrompt(1, 'Updated');
  final state = controller.state;
  container.dispose();
  return state;
}

void main() {
  test('refresh does not overwrite an in-progress mutation', () async {
    final firstGetStarted = Completer<void>();
    final putStarted = Completer<void>();
    final putResponse = Completer<ApiResponse>();
    late _PromptApiClient client;
    var getCount = 0;
    client = _PromptApiClient((request) {
      if (request.method == 'GET') {
        getCount++;
        if (getCount == 1) {
          firstGetStarted.complete();
          return Future.syncValue(_promptsResponse(1, 'Original'));
        }
        return Future.syncValue(_promptsResponse(99, 'Stale refresh'));
      }

      putStarted.complete();
      return putResponse.future;
    });
    final container = ProviderContainer(
      overrides: [
        apiServiceProvider.overrideWithValue(
          ClientApi(ApiConfig(client: client)),
        ),
      ],
    );
    addTearDown(container.dispose);

    final controller = container.read(
      sessionPromptsControllerProvider('test-session').notifier,
    );
    await firstGetStarted.future;
    await _flushMicrotasks();

    final mutation = controller.editPrompt(1, 'Updated');
    await putStarted.future;
    check(controller.state.mutating).isTrue();

    await controller.refresh();

    check(getCount).equals(1);
    check(controller.state.mutating).isTrue();
    check(controller.state.revision).equals(1);
    check(controller.state.prompts.single.prompt).equals('Original');

    putResponse.complete(_promptsResponse(2, 'Updated'));
    await mutation;

    check(controller.state.mutating).isFalse();
    check(controller.state.revision).equals(2);
    check(controller.state.prompts.single.prompt).equals('Updated');
  });

  test('mutation waits for in-flight refresh and uses its revision', () async {
    final initialGetStarted = Completer<void>();
    final refreshStarted = Completer<void>();
    final refreshResponse = Completer<ApiResponse>();
    final updateStarted = Completer<void>();
    final updateResponse = Completer<ApiResponse>();
    var getCount = 0;
    late final _PromptApiClient client;
    client = _PromptApiClient((request) {
      if (request.method == 'GET') {
        getCount++;
        if (getCount == 1) {
          initialGetStarted.complete();
          return Future.syncValue(_promptsResponse(1, 'Original'));
        }
        refreshStarted.complete();
        return refreshResponse.future;
      }
      updateStarted.complete();
      return updateResponse.future;
    });
    final container = _containerFor(client);
    addTearDown(container.dispose);
    final controller = container.read(
      sessionPromptsControllerProvider('test-session').notifier,
    );
    await initialGetStarted.future;
    await _flushMicrotasks();
    final refresh = controller.refresh();
    await refreshStarted.future;
    final mutation = controller.editPrompt(1, 'Updated');
    check(controller.state.mutating).isTrue();
    check(
      client.requests.where((request) => request.method == 'PUT'),
    ).isEmpty();

    refreshResponse.complete(_promptsResponse(7, 'Refreshed'));
    await refresh;
    await updateStarted.future;
    final updateRequest = client.requests.singleWhere(
      (request) => request.method == 'PUT',
    );
    check(
      (jsonDecode(updateRequest.body! as String)
          as Map<String, dynamic>)['expected_revision'],
    ).equals(7);
    check(controller.state.mutating).isTrue();

    updateResponse.complete(_promptsResponse(8, 'Updated'));
    await mutation;
    check(controller.state.mutating).isFalse();
    check(controller.state.revision).equals(8);
    check(controller.state.prompts.single.prompt).equals('Updated');
    check(getCount).equals(2);
  });

  test('does not mutate when a pending refresh fails', () async {
    final initialGetStarted = Completer<void>();
    final refreshStarted = Completer<void>();
    final refreshResponse = Completer<ApiResponse>();
    var getCount = 0;
    final client = _PromptApiClient((request) {
      if (request.method == 'GET') {
        getCount++;
        if (getCount == 1) {
          initialGetStarted.complete();
          return Future.syncValue(_promptsResponse(1, 'Original'));
        }
        refreshStarted.complete();
        return refreshResponse.future;
      }
      return Future.syncValue(_promptsResponse(2, 'Unexpected PUT'));
    });
    final container = _containerFor(client);
    addTearDown(container.dispose);
    final controller = container.read(
      sessionPromptsControllerProvider('test-session').notifier,
    );
    await initialGetStarted.future;
    await _flushMicrotasks();

    final refresh = controller.refresh();
    await refreshStarted.future;
    final mutation = controller.editPrompt(1, 'Unconfirmed');
    check(controller.state.mutating).isTrue();
    check(await controller.editPrompt(1, 'Overlapping')).isFalse();

    refreshResponse.complete(ApiResponse(statusCode: 503, body: ''));
    await refresh;
    check(await mutation).isFalse();

    check(
      client.requests.where((request) => request.method == 'PUT'),
    ).isEmpty();
    check(controller.state.revision).equals(1);
    check(controller.state.prompts.single.prompt).equals('Original');
    check(controller.state.failure).equals(SessionPromptsFailure.network);
    check(controller.state.mutating).isFalse();
  });

  test('skips overlapping mutations until the first is confirmed', () async {
    final firstGetStarted = Completer<void>();
    final updateStarted = Completer<void>();
    final updateResponse = Completer<ApiResponse>();
    var putCount = 0;
    final client = _PromptApiClient((request) {
      if (request.method == 'GET') {
        firstGetStarted.complete();
        return Future.syncValue(_promptsResponse(1, 'Original'));
      }
      putCount++;
      updateStarted.complete();
      return updateResponse.future;
    });
    final container = _containerFor(client);
    addTearDown(container.dispose);
    final controller = container.read(
      sessionPromptsControllerProvider('test-session').notifier,
    );
    await firstGetStarted.future;
    await _flushMicrotasks();

    final firstMutation = controller.editPrompt(1, 'First');
    await updateStarted.future;
    await controller.editPrompt(1, 'Second');
    check(controller.state.mutating).isTrue();
    check(putCount).equals(1);

    updateResponse.complete(_promptsResponse(2, 'First'));
    await firstMutation;
    check(controller.state.mutating).isFalse();
    check(controller.state.revision).equals(2);
    check(controller.state.prompts.single.prompt).equals('First');
    check(putCount).equals(1);
  });

  test('keeps mutation active through failure recovery', () async {
    final firstGetStarted = Completer<void>();
    final recoveryStarted = Completer<void>();
    final recoveryResponse = Completer<ApiResponse>();
    var getCount = 0;
    final client = _PromptApiClient((request) {
      if (request.method == 'GET') {
        getCount++;
        if (getCount == 1) {
          firstGetStarted.complete();
          return Future.syncValue(_promptsResponse(1, 'Original'));
        }
        recoveryStarted.complete();
        return recoveryResponse.future;
      }
      return Future.syncValue(ApiResponse(statusCode: 500, body: ''));
    });
    final container = _containerFor(client);
    addTearDown(container.dispose);
    final controller = container.read(
      sessionPromptsControllerProvider('test-session').notifier,
    );
    await firstGetStarted.future;
    await _flushMicrotasks();

    final mutation = controller.editPrompt(1, 'Unconfirmed');
    await recoveryStarted.future;
    check(controller.state.mutating).isTrue();
    check(controller.state.revision).equals(1);
    check(controller.state.prompts.single.prompt).equals('Original');

    recoveryResponse.complete(_promptsResponse(3, 'Server value'));
    await mutation;
    check(controller.state.mutating).isFalse();
    check(
      controller.state.failure,
    ).equals(SessionPromptsFailure.unknownOutcome);
    check(controller.state.revision).equals(3);
    check(controller.state.prompts.single.prompt).equals('Server value');
  });

  test('does not apply mutation results after disposal', () async {
    final firstGetStarted = Completer<void>();
    final updateStarted = Completer<void>();
    final updateResponse = Completer<ApiResponse>();
    final client = _PromptApiClient((request) {
      if (request.method == 'GET') {
        firstGetStarted.complete();
        return Future.syncValue(_promptsResponse(1, 'Original'));
      }
      updateStarted.complete();
      return updateResponse.future;
    });
    final container = _containerFor(client);
    final controller = container.read(
      sessionPromptsControllerProvider('test-session').notifier,
    );
    await firstGetStarted.future;
    await _flushMicrotasks();

    final mutation = controller.editPrompt(1, 'Updated');
    await updateStarted.future;
    container.dispose();
    updateResponse.complete(_promptsResponse(2, 'Updated'));
    await mutation;
  });

  test('classifies validation API failures as validation errors', () async {
    final state = await _runMutationFailure(422);

    check(state.failure).equals(SessionPromptsFailure.validation);
    check(state.message).equals('This prompt change is not valid.');
    check(state.revision).equals(2);
    check(state.mutating).isFalse();
  });

  test(
    'uses the authoritative snapshot from a stale revision response',
    () async {
      final firstGetStarted = Completer<void>();
      final client = _PromptApiClient((request) {
        if (request.method == 'GET') {
          firstGetStarted.complete();
          return Future.syncValue(_promptsResponse(1, 'Original'));
        }
        return Future.syncValue(
          ApiResponse(
            statusCode: 409,
            body: jsonEncode({
              'revision': 9,
              'prompts': [
                {
                  'id': 2,
                  'prompt': 'Authoritative',
                  'position': 0,
                  'consumed_round_numbers': <int>[],
                },
              ],
              'message': 'A newer prompt list is available.',
            }),
          ),
        );
      });
      final container = _containerFor(client);
      addTearDown(container.dispose);
      final controller = container.read(
        sessionPromptsControllerProvider('test-session').notifier,
      );
      await firstGetStarted.future;
      await _flushMicrotasks();

      await controller.editPrompt(1, 'Unconfirmed');

      check(controller.state.failure).equals(SessionPromptsFailure.conflict);
      check(
        controller.state.message,
      ).equals('A newer prompt list is available.');
      check(controller.state.revision).equals(9);
      check(controller.state.prompts.single.prompt).equals('Authoritative');
      check(controller.state.mutating).isFalse();
    },
  );

  test(
    'preserves the confirmed snapshot when failure recovery also fails',
    () async {
      final firstGetStarted = Completer<void>();
      var getCount = 0;
      final client = _PromptApiClient((request) {
        if (request.method == 'GET') {
          getCount++;
          if (getCount == 1) {
            firstGetStarted.complete();
            return Future.syncValue(_promptsResponse(4, 'Confirmed'));
          }
          return Future.syncValue(ApiResponse(statusCode: 503, body: ''));
        }
        return Future.syncValue(ApiResponse(statusCode: 500, body: ''));
      });
      final container = _containerFor(client);
      addTearDown(container.dispose);
      final controller = container.read(
        sessionPromptsControllerProvider('test-session').notifier,
      );
      await firstGetStarted.future;
      await _flushMicrotasks();

      await controller.editPrompt(1, 'Unconfirmed');

      check(
        controller.state.failure,
      ).equals(SessionPromptsFailure.unknownOutcome);
      check(controller.state.message).equals(
        'The save may have succeeded. Review the prompt list before trying again. Unable to refresh prompts.',
      );
      check(controller.state.revision).equals(4);
      check(controller.state.prompts.single.prompt).equals('Confirmed');
      check(controller.state.mutating).isFalse();
    },
  );

  test('classifies server API failures as unknown outcomes', () async {
    final state = await _runMutationFailure(500);

    check(state.failure).equals(SessionPromptsFailure.unknownOutcome);
    check(state.message).equals(
      'The save may have succeeded. Review the prompt list before trying again.',
    );
    check(state.revision).equals(2);
    check(state.mutating).isFalse();
  });
}
