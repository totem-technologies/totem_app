import 'dart:async';

import 'package:checks/checks.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/server_participant_admission.dart';
import 'package:totem_core/features/sessions/repositories/keeper_admission_repository.dart';
import 'package:totem_core/features/sessions/repositories/participant_admission_repository.dart';

final _now = DateTime.utc(2026);

class _ParticipantRepository extends Mock
    implements ParticipantAdmissionRepository {}

class _KeeperRepository extends Mock implements KeeperAdmissionRepository {}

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

void main() {
  test('admitted status requires a connected room and media permissions', () {
    fakeAsync((async) {
      final participantRepository = _ParticipantRepository();
      final keeperRepository = _KeeperRepository();
      final connection = _Connection()..hasMediaPermissions = true;
      when(
        () => participantRepository.me(sessionSlug: 'session'),
      ).thenAnswer((_) async => _view('admitted'));
      when(
        () => keeperRepository.sync(sessionSlug: 'session'),
      ).thenAnswer((_) async {});
      final admission = ServerParticipantAdmission(
        repository: participantRepository,
        keeperRepository: keeperRepository,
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

  test('blocked requests map terminal reasons to participant outcomes', () {
    for (final (reason, expected) in [
      ('permanently_declined', AdmissionStatus.denied),
      ('expired', AdmissionStatus.expired),
      ('cancelled', AdmissionStatus.cancelled),
    ]) {
      fakeAsync((async) {
        final participantRepository = _ParticipantRepository();
        final keeperRepository = _KeeperRepository();
        when(
          () => participantRepository.me(sessionSlug: 'session'),
        ).thenAnswer((_) async => _view('waiting'));
        when(
          () => keeperRepository.sync(sessionSlug: 'session'),
        ).thenAnswer((_) async {});
        final admission = ServerParticipantAdmission(
          repository: participantRepository,
          keeperRepository: keeperRepository,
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
      final participantRepository = _ParticipantRepository();
      final keeperRepository = _KeeperRepository();
      final connection = _Connection();
      when(
        () => participantRepository.me(sessionSlug: 'session'),
      ).thenAnswer((_) async => _view('admitted'));
      when(
        () => keeperRepository.sync(sessionSlug: 'session'),
      ).thenAnswer((_) async {});
      final admission = ServerParticipantAdmission(
        repository: participantRepository,
        keeperRepository: keeperRepository,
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

  test(
    'reconnection refreshes server admission before resynchronizing',
    () async {
      final participantRepository = _ParticipantRepository();
      final keeperRepository = _KeeperRepository();
      final connection = _Connection()..hasMediaPermissions = true;
      when(
        () => participantRepository.me(sessionSlug: 'session'),
      ).thenAnswer((_) async => _view('admitted'));
      var syncCount = 0;
      final secondSync = Completer<void>();
      when(() => keeperRepository.sync(sessionSlug: 'session')).thenAnswer((
        _,
      ) async {
        if (++syncCount == 2) secondSync.complete();
      });
      final admission = ServerParticipantAdmission(
        repository: participantRepository,
        keeperRepository: keeperRepository,
        sessionSlug: 'session',
        connection: connection,
        initial: _join(_view('waiting')),
      );

      await admission.start();
      connection.events.add(ServerAdmissionConnectionEvent.reconnected);
      await secondSync.future;
      check(admission.status).equals(AdmissionStatus.approved);
      check(syncCount).equals(2);
      await admission.dispose();
    },
  );

  test('disposing during a refresh ignores the stale response', () async {
    final participantRepository = _ParticipantRepository();
    final keeperRepository = _KeeperRepository();
    final response = Completer<AdmissionView>();
    when(
      () => participantRepository.me(sessionSlug: 'session'),
    ).thenAnswer((_) => response.future);
    when(
      () => keeperRepository.sync(sessionSlug: 'session'),
    ).thenAnswer((_) async {});
    final connection = _Connection();
    final admission = ServerParticipantAdmission(
      repository: participantRepository,
      keeperRepository: keeperRepository,
      sessionSlug: 'session',
      connection: connection,
      initial: _join(_view('waiting')),
    );

    final started = admission.start();
    await admission.dispose();
    response.complete(_view('admitted'));
    await started;
    check(admission.status).equals(AdmissionStatus.pending);
    verifyNever(() => keeperRepository.sync(sessionSlug: 'session'));
  });

  test('cancel sends the current request ID and updates status', () async {
    final participantRepository = _ParticipantRepository();
    final keeperRepository = _KeeperRepository();
    final connection = _Connection();
    when(
      () => participantRepository.me(sessionSlug: 'session'),
    ).thenAnswer((_) async => _view('waiting'));
    when(
      () => keeperRepository.sync(sessionSlug: 'session'),
    ).thenAnswer((_) async {});
    when(
      () =>
          keeperRepository.cancel(sessionSlug: 'session', requestId: 'request'),
    ).thenAnswer((_) async {});
    final admission = ServerParticipantAdmission(
      repository: participantRepository,
      keeperRepository: keeperRepository,
      sessionSlug: 'session',
      connection: connection,
      initial: _join(_view('waiting')),
    );
    await admission.start();
    await admission.cancel();
    check(admission.status).equals(AdmissionStatus.cancelled);
    verify(
      () =>
          keeperRepository.cancel(sessionSlug: 'session', requestId: 'request'),
    ).called(1);
    await admission.dispose();
  });
}
