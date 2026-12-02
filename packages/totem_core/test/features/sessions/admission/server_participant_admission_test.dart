import 'dart:async';
import 'dart:convert';

import 'package:checks/checks.dart';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/server_participant_admission.dart';

import '../../../setup.dart';

final _now = DateTime.utc(2026);

class _FakeApiClient implements ApiClient {
  _FakeApiClient(this.onRequest);

  final Future<ApiResponse> Function(ApiRequest) onRequest;
  final requests = <ApiRequest>[];

  @override
  Uri get baseUrl => Uri.parse('http://localhost');

  @override
  Future<ApiResponse> send(ApiRequest request) {
    requests.add(request);
    return onRequest(request);
  }

  @override
  Future<StreamedApiResponse> sendStreaming(ApiRequest request) =>
      throw UnimplementedError();

  @override
  Future<void> close() => Future.value();
}

class _AdmissionApi {
  AdmissionView view = _view('waiting');
  Completer<ApiResponse>? firstRefresh;
  Completer<void>? syncGate;
  bool cancelFails = false;
  int refreshCount = 0;
  int syncCount = 0;

  late final apiService = ClientApi(
    ApiConfig(
      client: _FakeApiClient((request) async {
        if (request.path.endsWith('/admission/me')) {
          refreshCount++;
          if (refreshCount == 1 && firstRefresh != null) {
            return await firstRefresh!.future;
          }
          return ApiResponse(statusCode: 200, body: jsonEncode(view.toJson()));
        }
        if (request.path.endsWith('/admission/sync')) {
          syncCount++;
          await syncGate?.future;
          return ApiResponse(statusCode: 204, body: '');
        }
        if (request.path.contains('/admission/entries/')) {
          return ApiResponse(
            statusCode: cancelFails ? 500 : 204,
            body: cancelFails
                ? '{"code":"invalid_transition","message":"cancel failed"}'
                : '',
          );
        }
        throw StateError('Unexpected admission request: ${request.path}');
      }),
    ),
  );
}

class _Connection implements ServerAdmissionConnection {
  final events = StreamController<ServerAdmissionConnectionEvent>.broadcast(
    sync: true,
  );
  @override
  bool isConnected = true;
  @override
  bool hasMediaPermissions = false;

  @override
  Stream<ServerAdmissionConnectionEvent> get admissionEvents => events.stream;
  @override
  Future<void> dispose() => events.close();
}

JoinResponse _join(AdmissionView admission) =>
    JoinResponse(token: 'unused', isAlreadyPresent: true, admission: admission);

AdmissionView _view(
  String state, {
  String? reason,
  String? requestId = 'request',
  DateTime? expiresAt,
}) => AdmissionView(
  state: AdmissionViewState.fromJson(state),
  reason: Omittable<String?>(reason),
  requestId: Omittable<String?>(requestId),
  expiresAt: Omittable<DateTime?>(expiresAt),
);

ApiResponse _viewResponse(AdmissionView view) =>
    ApiResponse(statusCode: 200, body: jsonEncode(view.toJson()));

void main() {
  setupAppConfig();
  silenceLogger();

  test('admitted status requires a connected room and media permissions', () {
    fakeAsync((async) {
      final api = _AdmissionApi()..view = _view('admitted');
      final connection = _Connection()..hasMediaPermissions = true;
      final admission = ServerParticipantAdmission(
        apiService: api.apiService,
        sessionSlug: 'session',
        connection: connection,
        initial: _join(_view('waiting')),
        now: () => _now.add(async.elapsed),
      );
      addTearDown(admission.dispose);

      admission.start();
      async.flushMicrotasks();

      check(admission.status).equals(AdmissionStatus.approved);
    });
  });

  test(
    'already admitted start does not wait for refresh or attendance sync',
    () async {
      final api = _AdmissionApi()
        ..view = _view('admitted')
        ..firstRefresh = Completer<ApiResponse>()
        ..syncGate = Completer<void>();
      final connection = _Connection()..hasMediaPermissions = true;
      final admission = ServerParticipantAdmission(
        apiService: api.apiService,
        sessionSlug: 'session',
        connection: connection,
        initial: _join(_view('admitted')),
      );

      await admission.start();

      check(admission.status).equals(AdmissionStatus.approved);
      check(api.refreshCount).equals(1);
      check(api.syncCount).equals(1);
      api.firstRefresh!.complete(_viewResponse(_view('admitted')));
      api.syncGate!.complete();
      await admission.dispose();
    },
  );

  test(
    'permission grant approves known admitted snapshot before refresh completes',
    () async {
      final api = _AdmissionApi()
        ..view = _view('admitted')
        ..firstRefresh = Completer<ApiResponse>();
      final connection = _Connection();
      final admission = ServerParticipantAdmission(
        apiService: api.apiService,
        sessionSlug: 'session',
        connection: connection,
        initial: _join(_view('admitted')),
      );

      await admission.start();
      check(admission.status).equals(AdmissionStatus.pending);
      connection.hasMediaPermissions = true;
      connection.events.add(ServerAdmissionConnectionEvent.permissionsChanged);

      check(admission.status).equals(AdmissionStatus.approved);
      check(api.refreshCount).equals(1);
      api.firstRefresh!.complete(_viewResponse(_view('admitted')));
      await admission.dispose();
    },
  );

  test(
    'pending start can approve while its initial refresh is in flight',
    () async {
      final api = _AdmissionApi()
        ..view = _view('admitted')
        ..firstRefresh = Completer<ApiResponse>()
        ..syncGate = Completer<void>();
      final connection = _Connection()..hasMediaPermissions = true;
      final admission = ServerParticipantAdmission(
        apiService: api.apiService,
        sessionSlug: 'session',
        connection: connection,
        initial: _join(_view('waiting')),
      );
      final approved = admission.changes.firstWhere(
        (status) => status == AdmissionStatus.approved,
      );

      await admission.start();
      check(admission.status).equals(AdmissionStatus.pending);
      connection.events.add(ServerAdmissionConnectionEvent.permissionsChanged);
      api.firstRefresh!.complete(_viewResponse(_view('admitted')));

      await approved;
      check(admission.status).equals(AdmissionStatus.approved);
      check(api.syncCount).equals(1);
      check(api.syncGate!.isCompleted).isFalse();
      api.syncGate!.complete();
      await admission.dispose();
    },
  );

  test('blocked requests map terminal reasons to participant outcomes', () {
    for (final (reason, expected) in [
      ('permanently_declined', AdmissionStatus.denied),
      ('expired', AdmissionStatus.expired),
      ('cancelled', AdmissionStatus.cancelled),
    ]) {
      fakeAsync((async) {
        final api = _AdmissionApi();
        final admission = ServerParticipantAdmission(
          apiService: api.apiService,
          sessionSlug: 'session',
          connection: _Connection(),
          initial: _join(
            reason == 'permanently_declined'
                ? _view('blocked', reason: reason)
                : _view('not_waiting', reason: reason),
          ),
          now: () => _now.add(async.elapsed),
        );
        addTearDown(admission.dispose);

        admission.start();
        async.flushMicrotasks();

        check(admission.status).equals(expected);
      });
    }
  });

  test(
    'admission waits for local media permission after server approval',
    () async {
      final api = _AdmissionApi()..view = _view('admitted');
      final connection = _Connection();
      final admission = ServerParticipantAdmission(
        apiService: api.apiService,
        sessionSlug: 'session',
        connection: connection,
        initial: _join(_view('waiting')),
      );

      await admission.start();
      check(admission.status).equals(AdmissionStatus.pending);
      connection.hasMediaPermissions = true;
      connection.events.add(ServerAdmissionConnectionEvent.permissionsChanged);
      await admission.refresh();
      check(admission.status).equals(AdmissionStatus.approved);
      await admission.dispose();
    },
  );

  test('missed admission notifications trigger bounded refreshes', () {
    fakeAsync((async) {
      final api = _AdmissionApi();
      final connection = _Connection();
      final admission = ServerParticipantAdmission(
        apiService: api.apiService,
        sessionSlug: 'session',
        connection: connection,
        initial: _join(_view('waiting')),
      );
      addTearDown(admission.dispose);

      admission.start();
      async
        ..flushMicrotasks()
        ..elapse(const Duration(seconds: 200))
        ..flushMicrotasks();
      check(api.refreshCount).equals(6);

      connection.events.add(ServerAdmissionConnectionEvent.reconnected);
      async
        ..flushMicrotasks()
        ..elapse(const Duration(seconds: 2))
        ..flushMicrotasks();
      check(api.refreshCount).equals(8);
    });
  });

  test(
    'reconnection refreshes server admission before resynchronizing',
    () async {
      final api = _AdmissionApi()..view = _view('admitted');
      final connection = _Connection()..hasMediaPermissions = true;
      final admission = ServerParticipantAdmission(
        apiService: api.apiService,
        sessionSlug: 'session',
        connection: connection,
        initial: _join(_view('waiting')),
      );
      final approved = admission.changes.firstWhere(
        (status) => status == AdmissionStatus.approved,
      );

      await admission.start();
      await approved;
      await pumpEventQueue();
      connection.events.add(ServerAdmissionConnectionEvent.reconnected);
      await pumpEventQueue();

      check(admission.status).equals(AdmissionStatus.approved);
      check(api.syncCount).equals(2);
      await admission.dispose();
    },
  );

  test('disposing during a refresh ignores the stale response', () async {
    final api = _AdmissionApi()..firstRefresh = Completer<ApiResponse>();
    final admission = ServerParticipantAdmission(
      apiService: api.apiService,
      sessionSlug: 'session',
      connection: _Connection(),
      initial: _join(_view('waiting')),
    );

    final started = admission.start();
    await admission.dispose();
    api.firstRefresh!.complete(_viewResponse(_view('admitted')));
    await started;

    check(admission.status).equals(AdmissionStatus.idle);
    check(api.syncCount).equals(0);
  });

  test('failed cancellation keeps the original expiry effective', () {
    fakeAsync((async) {
      final expiresAt = _now.add(const Duration(seconds: 5));
      final api = _AdmissionApi()
        ..cancelFails = true
        ..view = _view('waiting', expiresAt: expiresAt);
      final admission = ServerParticipantAdmission(
        apiService: api.apiService,
        sessionSlug: 'session',
        connection: _Connection(),
        initial: _join(_view('waiting', expiresAt: expiresAt)),
        now: () => _now.add(async.elapsed),
      );
      addTearDown(admission.dispose);
      admission.start();
      async.flushMicrotasks();
      var cancellationFailed = false;
      unawaited(
        admission.cancel().then(
          (_) {},
          onError: (_) {
            cancellationFailed = true;
          },
        ),
      );
      async.flushMicrotasks();
      check(cancellationFailed).isTrue();
      check(admission.status).equals(AdmissionStatus.pending);

      async
        ..elapse(const Duration(seconds: 5))
        ..flushMicrotasks();
      check(admission.status).equals(AdmissionStatus.expired);
    });
  });

  test('cancel sends the current request ID and updates status', () async {
    final api = _AdmissionApi();
    final admission = ServerParticipantAdmission(
      apiService: api.apiService,
      sessionSlug: 'session',
      connection: _Connection(),
      initial: _join(_view('waiting')),
    );

    await admission.start();
    await admission.cancel();

    check(admission.status).equals(AdmissionStatus.cancelled);
    check(api.refreshCount).equals(1);
    await admission.dispose();
  });
}
