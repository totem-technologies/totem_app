import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/sessions/admission/session_admission_service.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_runtime.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

import '../controllers/core/session_controller_mock.dart';
import '../transport/fake_session_transport.dart';

class _Client extends Fake implements ApiClient {
  final requests = <ApiRequest>[];
  late FutureOr<ApiResponse> Function(ApiRequest) respond;

  @override
  Uri get baseUrl => Uri.parse('https://example.test');

  @override
  Future<ApiResponse> send(ApiRequest request) async {
    requests.add(request);
    return await respond(request);
  }
}

class _KeeperSession extends FakeSessionController {
  _KeeperSession(this.runtime);

  @override
  final SessionRuntime runtime;

  @override
  SessionRoomState get admissionState => state;

  @override
  SessionDetailSchema? get session => null;
}

Future<(_KeeperSession, SessionAdmissionService)> _setup(
  WidgetTester tester,
  _Client client,
) async {
  final connection = FakeSessionTransport()
    ..localIdentity = 'keeper-1'
    ..connectionState = SessionTransportConnectionState.connected;
  final runtime = SessionRuntime(
    onEvent: (_) {},
    onCleanup: () async {},
    onJoined: () {},
    retainEntry: () => () {},
    onError: Error.throwWithStackTrace,
    onCancel: () {},
    activateInfrastructure: (_) async {},
    deactivateInfrastructure: (_) async {},
  );
  await runtime.join(
    offer: ConnectedSessionLease(connection),
    operation: (_) async => SessionJoinResult.success,
  );
  final session = _KeeperSession(runtime)
    ..mockTransport = connection
    ..isCurrentUserKeeperValue = true;
  final container = ProviderContainer(
    overrides: [
      apiServiceProvider.overrideWithValue(
        ClientApi(ApiConfig(client: client)),
      ),
    ],
  );
  final provider = Provider(
    (ref) =>
        SessionAdmissionService(ref, session, now: tester.binding.clock.now),
  );
  final service = container.read(provider);
  runtime.admission = service;
  addTearDown(() async {
    await runtime.dispose();
    container.dispose();
  });
  return (session, service);
}

AdmissionEntry _request(String id, {DateTime? expiresAt}) => AdmissionEntry(
  user: PublicUserSchema(
    profileAvatarType: ProfileAvatarTypeEnum.td,
    dateCreated: DateTime.utc(2024),
  ),
  requestId: id,
  expiresAt: Omittable(expiresAt),
);

ApiResponse _queue(
  List<AdmissionEntry> waiting, {
  List<AdmissionEntry> declined = const [],
}) => ApiResponse(
  statusCode: 200,
  body: jsonEncode(
    AdmissionSnapshot(
      approvalRequired: true,
      waiting: waiting,
      permanentlyDeclined: declined,
      admitted: const [],
    ).toJson(),
  ),
);

ApiResponse _unavailable() => ApiResponse(statusCode: 503, body: '');

void main() {
  testWidgets(
    'an initial snapshot failure is recoverable with an explicit refresh',
    (tester) async {
      final client = _Client()..respond = (_) => _unavailable();
      final (_, service) = await _setup(tester, client);
      service.sync();
      await tester.pump();
      check(service.snapshot).isNull();
      check(service.loading).isFalse();
      check(service.error).isNotNull();

      final request = _request('waiting');
      client.respond = (_) => _queue([request]);
      service.sync();
      await tester.pump();
      check(service.requests).deepEquals([request]);
      check(service.error).isNull();
    },
  );

  testWidgets(
    'the nearest expiration refreshes the queue without deleting locally or spinning',
    (tester) async {
      final client = _Client();
      final (_, service) = await _setup(tester, client);
      final now = tester.binding.clock.now();
      final first = _request(
        'first',
        expiresAt: now.add(const Duration(seconds: 5)),
      );
      final next = _request(
        'next',
        expiresAt: now.add(const Duration(minutes: 2)),
      );
      client.respond = (_) => _queue([next, first]);
      service.sync();
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      check(client.requests).length.equals(1);
      await tester.pump(const Duration(seconds: 1));
      check(client.requests).length.equals(2);
      // The server still includes the first request even though the local clock
      // reached its deadline. A past deadline cannot cause a tight loop.
      check(service.requests).deepEquals([next, first]);
      client.respond = (_) => _unavailable();
      await tester.pump(const Duration(seconds: 1));
      check(client.requests).length.equals(2);
      await tester.pump(const Duration(seconds: 30));
      check(service.error).isNotNull();
      check(service.requests).deepEquals([next, first]);

      client.respond = (_) => _queue([]);
      await tester.pump(const Duration(seconds: 30));
      check(service.requests).isEmpty();
      final reads = client.requests.length;
      await tester.pump(const Duration(minutes: 3));
      check(client.requests).length.equals(reads);
    },
  );

  testWidgets(
    'authority loss immediately clears private lists and discards an in-flight response',
    (tester) async {
      final client = _Client()
        ..respond = (_) =>
            _queue([_request('waiting')], declined: [_request('declined')]);
      final (session, service) = await _setup(tester, client);
      service.sync();
      await tester.pump();
      check(service.requests).isNotEmpty();
      check(service.snapshot!.permanentlyDeclined).isNotEmpty();
      final pending = Completer<ApiResponse>();
      client.respond = (_) => pending.future;
      service.sync();
      check(service.loading).isTrue();

      session.isCurrentUserKeeperValue = false;
      service.sync();
      check(service.snapshot).isNull();
      check(service.requests).isEmpty();
      pending.complete(_queue([_request('private')]));
      await tester.pump();
      check(service.snapshot).isNull();
      check(service.loading).isFalse();
    },
  );

  testWidgets('a failed Admit All refreshes the IDs before the next attempt', (
    tester,
  ) async {
    final old = _request('expired');
    final remaining = _request('remaining');
    final client = _Client()..respond = (_) => _queue([old, remaining]);
    final (_, service) = await _setup(tester, client);
    service.sync();
    await tester.pump();
    client.respond = (request) =>
        request.method == 'POST' ? _unavailable() : _queue([remaining]);
    check(await service.admitAll()).isFalse();
    await tester.pump();
    check(service.requests).deepEquals([remaining]);
    client.respond = (request) => request.method == 'POST'
        ? ApiResponse(statusCode: 204, body: '')
        : _queue([]);
    check(await service.admitAll()).isTrue();
    await tester.pump();
    final decisions = client.requests.where(
      (request) => request.method == 'POST',
    );
    final payload = AdmissionDecisionInput.fromJson(
      jsonDecode(decisions.last.body! as String) as Map<String, dynamic>,
    );
    check(payload.requestIds).deepEquals(['remaining']);
  });
}
