// ignore_for_file: cascade_invocations

import 'dart:async';

import 'package:checks/checks.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod/riverpod.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/permissions/media_control.dart';
import 'package:totem_core/features/permissions/model.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_runtime.dart';
import 'package:totem_core/features/sessions/controllers/features/session_device_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/features/sessions/services/session_commands.dart';

import '../../livekit_mocks.dart';
import '../../session_test_mocks.dart';
import '../../transport/fake_session_transport.dart';

class _ControlledSessionRepository extends SessionRepository {
  _ControlledSessionRepository(
    super.ref, {
    this.onRemove,
    this.onAccept,
    this.started,
    this.response,
  });
  final Future<void> Function()? onRemove;
  final Future<RoomState> Function()? onAccept;
  final Completer<void>? started;
  final Completer<RoomState>? response;

  @override
  Future<void> removeParticipant(String slug, String identity) =>
      onRemove?.call() ?? Future.value();

  @override
  Future<RoomState> acceptTotem(String slug, int version) => onAccept!();

  @override
  Future<RoomState> forcePassTotem(String slug, int version) {
    started!.complete();
    return response!.future;
  }
}

class _TestDeviceController extends SessionDeviceController {
  _TestDeviceController(this.devices);

  final FakeSessionDeviceController devices;

  @override
  SessionDeviceState build(SessionController session) =>
      const SessionDeviceState(
        selectedCameraDeviceId: null,
        selectedAudioOutputDeviceId: null,
        isSpeakerphoneEnabled: false,
        isMicrophoneEnabled: true,
        isCameraEnabled: false,
        isMicrophoneOn: true,
      );

  @override
  Future<void> disableMicrophone() async {
    await devices.disableMicrophone();
    devices.controlState.microphoneOn = false;
  }

  @override
  Future<TurnOnOutcome> turnOn(MediaKind kind) => devices.turnOn(kind);

  @override
  void flagNeedsAttention(MediaKind kind) => devices.flagNeedsAttention(kind);
}

/// Controllable connection/cleanup boundary for the real presence coordinator.
class _PresenceSession extends FakeSessionController {
  _PresenceSession(this.fixture) : super(fixture: fixture);

  final FakeSessionControllerFixture fixture;
  bool _connectionOpen = true;
  int _cleanedConnections = 0;
  final _leaveStarted = Completer<void>();
  Completer<void>? _leaveGate;
  Error? _leaveFailure;
  int _leaveCalls = 0;

  bool connectionIsOpen() => _connectionOpen;
  int cleanedConnectionCount() => _cleanedConnections;
  int leaveCallCount() => _leaveCalls;
  Future<void> leaveStarted() => _leaveStarted.future;
  Completer<void> holdLeaveWith(Completer<void> gate) => _leaveGate = gate;

  @override
  Future<void> disconnectFromRoom() async {
    _leaveCalls++;
    if (!_leaveStarted.isCompleted) _leaveStarted.complete();
    await _leaveGate?.future;
    if (_leaveFailure case final failure?) throw failure;
    _connectionOpen = false;
    _cleanedConnections++;
    fixture.disconnectFromRoomCalled = true;
  }
}

class _PresenceHarness {
  _PresenceHarness()
    : session = _PresenceSession(FakeSessionControllerFixture()) {
    devices = FakeSessionDeviceController();
    container = ProviderContainer(
      overrides: [
        sessionDeviceControllerProvider(
          session,
        ).overrideWith(() => _TestDeviceController(devices)),
      ],
    );
    subscription = container.listen(
      sessionKeeperControllerProvider(session),
      (_, _) {},
    );
    controller = container.read(
      sessionKeeperControllerProvider(session).notifier,
    );
    addTearDown(() {
      subscription.close();
      container.dispose();
    });
  }
  late final _PresenceSession session;
  late final FakeSessionDeviceController devices;
  late final ProviderContainer container;
  late final ProviderSubscription<void> subscription;
  late final SessionKeeperController controller;
}

Future<SessionCommandFailureKind> _failureKind(Future<void> action) async {
  try {
    await action;
  } on SessionCommandException catch (failure) {
    return failure.kind;
  }
  throw StateError('Expected a session command failure');
}

void main() {
  Future<void> attachAttempt(
    FakeSessionController session,
    FakeSessionControllerFixture fixture,
  ) async {
    final factory = FakeSessionTransportFactory(
      configure: (transport) => transport.localIdentity = 'user-2',
    );
    final runtime = SessionRuntime(
      factory: factory,
      onEvent: (_) {},
      onCancel: () {},
      onCleanup: () async {},
      onJoined: () {},
      onError: (_, _) {},
      activateInfrastructure: (_) async {},
      deactivateInfrastructure: (_) async {},
      retainEntry: () => () {},
    );
    registerSessionRuntime(session, runtime);
    runtime.admission = fixture.admission;
    await runtime.join(
      operation: (_) async {
        runtime.installCompatibilityTransport(factory.create());
        runtime.observeCompatibilityTransport();
        return SessionJoinResult.success;
      },
    );
    addTearDown(runtime.dispose);
  }

  group('SessionKeeperController', () {
    group('Keeper presence lifecycle', () {
      test(
        'active loss mutes, repeated loss resets the deadline, and reconnect prevents exit',
        () {
          fakeAsync((clock) {
            final h = _PresenceHarness();
            h.controller.onKeeperDisconnected(RoomStatus.active);
            clock.flushMicrotasks();
            check(h.devices.controlState.microphoneOn).isFalse();

            clock.elapse(const Duration(minutes: 2));
            h.controller.onKeeperDisconnected(RoomStatus.active);
            clock.elapse(const Duration(minutes: 1));
            clock.flushMicrotasks();
            // The first deadline has passed, but the replacement grace period has not.
            check(h.session.leaveCallCount()).equals(0);
            check(h.session.connectionIsOpen()).isTrue();

            h.controller.onKeeperConnected();
            h.controller.onKeeperConnected();
            clock.elapse(const Duration(minutes: 4));
            clock.flushMicrotasks();
            check(h.session.leaveCallCount()).equals(0);
            check(h.session.cleanedConnectionCount()).equals(0);
          });
        },
      );

      test(
        'an expired active-room grace period disconnects and releases the connection once',
        () {
          fakeAsync((clock) {
            final h = _PresenceHarness();
            h.controller.onKeeperDisconnected(RoomStatus.active);
            clock.elapse(
              SessionKeeperController.keeperDisconnectionTimeout -
                  const Duration(microseconds: 1),
            );
            clock.flushMicrotasks();
            check(h.session.connectionIsOpen()).isTrue();
            check(h.session.leaveCallCount()).equals(0);

            clock.elapse(const Duration(microseconds: 1));
            clock.flushMicrotasks();
            check(h.session.fixture.disconnectFromRoomCalled).isTrue();
            check(h.session.connectionIsOpen()).isFalse();
            check(h.session.cleanedConnectionCount()).equals(1);
            clock.elapse(SessionKeeperController.keeperDisconnectionTimeout);
            clock.flushMicrotasks();
            check(h.session.leaveCallCount()).equals(1);
          });
        },
      );

      test(
        'waiting-room absence and repeated cancellation cannot end the session',
        () {
          fakeAsync((clock) {
            final h = _PresenceHarness();
            h.controller.onKeeperDisconnected(RoomStatus.waitingRoom);
            clock.elapse(SessionKeeperController.keeperDisconnectionTimeout);
            clock.flushMicrotasks();
            check(h.devices.controlState.microphoneOn).isTrue();
            check(h.session.leaveCallCount()).equals(0);

            h.controller.onKeeperDisconnected(RoomStatus.active);
            h.controller.disposePresenceTracking();
            h.controller.disposePresenceTracking();
            clock.elapse(SessionKeeperController.keeperDisconnectionTimeout);
            clock.flushMicrotasks();
            check(h.session.leaveCallCount()).equals(0);
            check(h.session.connectionIsOpen()).isTrue();
          });
        },
      );

      test(
        'timeout completion awaits connection cleanup rather than only starting leave',
        () async {
          final h = _PresenceHarness();
          final cleanup = h.session.holdLeaveWith(Completer<void>());
          h.controller.onKeeperDisconnected(RoomStatus.active);
          var completed = false;
          final leaving = h.controller.onKeeperDisconnectedTimeout().then(
            (_) => completed = true,
          );
          await h.session.leaveStarted();
          check(completed).isFalse();
          check(h.session.connectionIsOpen()).isTrue();
          check(h.session.cleanedConnectionCount()).equals(0);

          cleanup.complete();
          await leaving;
          check(completed).isTrue();
          check(h.session.fixture.disconnectFromRoomCalled).isTrue();
          check(h.session.cleanedConnectionCount()).equals(1);
        },
      );

      test(
        'lifecycle cleanup failure is not a successful timeout and can be retried explicitly',
        () async {
          final h = _PresenceHarness();
          final failure = StateError('connection cleanup failed');
          h.session._leaveFailure = failure;
          h.controller.onKeeperDisconnected(RoomStatus.active);
          await check(
            h.controller.onKeeperDisconnectedTimeout(),
          ).throws<StateError>();
          check(h.session.fixture.disconnectFromRoomCalled).isFalse();
          check(h.session.connectionIsOpen()).isTrue();
          check(h.session.cleanedConnectionCount()).equals(0);

          h.session._leaveFailure = null;
          await h.controller.onKeeperDisconnectedTimeout();
          check(h.session.fixture.disconnectFromRoomCalled).isTrue();
          check(h.session.cleanedConnectionCount()).equals(1);
        },
      );

      test(
        'removing the final provider listener cancels its timeout without closing the session',
        () async {
          final h = _PresenceHarness();
          final clock = FakeAsync();
          clock.run(
            (_) => h.controller.onKeeperDisconnected(RoomStatus.active),
          );
          clock.flushMicrotasks();
          check(h.devices.controlState.microphoneOn).isFalse();
          h.subscription.close();
          await h.container.pump();
          clock.elapse(SessionKeeperController.keeperDisconnectionTimeout);
          clock.flushMicrotasks();
          check(h.session.leaveCallCount()).equals(0);
          check(h.session.connectionIsOpen()).isTrue();
          check(h.session.cleanedConnectionCount()).equals(0);
        },
      );
    });
    group('removeParticipant', () {
      test(
        'rejects commands without an active attempt before contacting the backend',
        () async {
          final fixture = FakeSessionControllerFixture()
            ..isCurrentUserKeeperValue = true;
          final session = FakeSessionController(fixture: fixture);
          var backendCalls = 0;
          final container = ProviderContainer(
            overrides: [
              sessionRepositoryProvider.overrideWith(
                (ref) => _ControlledSessionRepository(
                  ref,
                  onRemove: () async => backendCalls++,
                ),
              ),
            ],
          );
          addTearDown(container.dispose);
          final controller = container.read(
            sessionKeeperControllerProvider(session).notifier,
          );
          check(
            await _failureKind(controller.removeParticipant('user-2')),
          ).equals(SessionCommandFailureKind.superseded);
          check(backendCalls).equals(0);
        },
      );
      test('does not remove while admission recovery is unavailable', () async {
        final fixture = FakeSessionControllerFixture()
          ..isCurrentUserKeeperValue = true;
        final session = FakeSessionController(fixture: fixture);
        await attachAttempt(session, fixture);
        var backendCalls = 0;
        final container = ProviderContainer(
          overrides: [
            sessionRepositoryProvider.overrideWith(
              (ref) => _ControlledSessionRepository(
                ref,
                onRemove: () async => backendCalls++,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        final controller = container.read(
          sessionKeeperControllerProvider(session).notifier,
        );
        await check(
          controller.removeParticipant('user-2'),
        ).throws<StateError>();
        check(backendCalls).equals(0);
      });

      test('notifies once after backend removal succeeds', () async {
        final fixture = FakeSessionControllerFixture()
          ..isCurrentUserKeeperValue = true;
        final session = FakeSessionController(fixture: fixture);
        await attachAttempt(session, fixture);
        final started = Completer<void>();
        final backend = Completer<void>();
        final removed = <String>[];
        final container = ProviderContainer(
          overrides: [
            sessionRepositoryProvider.overrideWith(
              (ref) => _ControlledSessionRepository(
                ref,
                onRemove: () async {
                  started.complete();
                  await backend.future;
                },
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        final controller = container.read(
          sessionKeeperControllerProvider(session).notifier,
        );
        (fixture.admission as FakeAdmissionService).onRevoke = (slug) async =>
            removed.add(slug);

        final removal = controller.removeParticipant('user-2');
        await started.future;
        check(removed).isEmpty();
        backend.complete();
        await removal;

        check(removed).deepEquals(['user-2']);
      });

      test(
        'reports an unknown backend outcome without claiming completed revocation',
        () async {
          final fixture = FakeSessionControllerFixture()
            ..isCurrentUserKeeperValue = true;
          final session = FakeSessionController(fixture: fixture);
          await attachAttempt(session, fixture);
          final removed = <String>[];
          final container = ProviderContainer(
            overrides: [
              sessionRepositoryProvider.overrideWith(
                (ref) => _ControlledSessionRepository(
                  ref,
                  onRemove: () async => throw StateError('removal failed'),
                ),
              ),
            ],
          );
          addTearDown(container.dispose);
          final controller = container.read(
            sessionKeeperControllerProvider(session).notifier,
          );
          (fixture.admission as FakeAdmissionService).onRevoke = (slug) async =>
              removed.add(slug);

          check(
            await _failureKind(controller.removeParticipant('user-2')),
          ).equals(SessionCommandFailureKind.unknownOutcome);
          check(removed).isEmpty();
        },
      );

      test('non-keeper neither removes nor notifies', () async {
        final fixture = FakeSessionControllerFixture();
        final session = FakeSessionController(fixture: fixture);
        await attachAttempt(session, fixture);
        var backendCalls = 0;
        final removed = <String>[];
        final container = ProviderContainer(
          overrides: [
            sessionRepositoryProvider.overrideWith(
              (ref) => _ControlledSessionRepository(
                ref,
                onRemove: () async => backendCalls++,
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        final controller = container.read(
          sessionKeeperControllerProvider(session).notifier,
        );
        (fixture.admission as FakeAdmissionService).onRevoke = (slug) async =>
            removed.add(slug);

        await check(
          controller.removeParticipant('user-2'),
        ).throws<SessionCommandException>();

        check(backendCalls).equals(0);
        check(removed).isEmpty();
      });
    });

    test(
      'a late Keeper room-state response cannot update a replacement attempt',
      () async {
        final factory = FakeSessionTransportFactory(
          configure: (transport) => transport.localIdentity = 'user-2',
        );
        final runtime = SessionRuntime(
          factory: factory,
          onEvent: (_) {},
          onCancel: () {},
          onCleanup: () async {},
          onJoined: () {},
          onError: (_, _) {},
          activateInfrastructure: (_) async {},
          deactivateInfrastructure: (_) async {},
          retainEntry: () => () {},
        );
        await runtime.join(
          operation: (_) async {
            runtime.installCompatibilityTransport(factory.create());
            runtime.observeCompatibilityTransport();
            return SessionJoinResult.success;
          },
        );
        final fixture = FakeSessionControllerFixture()
          ..isCurrentUserKeeperValue = true;
        final session = FakeSessionController(fixture: fixture);
        registerSessionRuntime(session, runtime);
        runtime.admission = fixture.admission;
        final previous = session.state.roomState;
        final started = Completer<void>();
        final response = Completer<RoomState>();
        final container = ProviderContainer(
          overrides: [
            sessionRepositoryProvider.overrideWith(
              (ref) => _ControlledSessionRepository(
                ref,
                started: started,
                response: response,
              ),
            ),
          ],
        );
        final subscription = container.listen(
          sessionKeeperControllerProvider(session),
          (_, _) {},
        );
        final command = container
            .read(sessionKeeperControllerProvider(session).notifier)
            .forcePassTotem();
        final failed = check(command).throws<SessionCommandException>();
        await started.future;
        await runtime.cleanup();
        await runtime.join(operation: (_) async => SessionJoinResult.success);
        response.complete(previous.copyWith(version: previous.version + 10));
        await failed;
        check(session.state.roomState).identicalTo(previous);
        await runtime.dispose();
        subscription.close();
        container.dispose();
      },
    );

    group('acceptTotem', () {
      Future<FakeSessionDeviceController> accept({
        required bool microphoneStarts,
      }) async {
        final fixture = FakeSessionControllerFixture()
          ..mockRoom = FakeRoom(MockLocalParticipant('user-2'));
        final session = FakeSessionController(fixture: fixture);
        await attachAttempt(session, fixture);
        final devices = FakeSessionDeviceController();
        devices.controlState
          ..microphoneOn = false
          ..microphoneStarts = microphoneStarts;
        fixture.mockDevices = devices;
        final container = ProviderContainer(
          overrides: [
            sessionDeviceControllerProvider(
              session,
            ).overrideWith(() => _TestDeviceController(devices)),
            sessionRepositoryProvider.overrideWith(
              (ref) => _ControlledSessionRepository(
                ref,
                onAccept: () async => session.state.roomState.copyWith(
                  version: session.state.roomState.version + 1,
                  status: RoomStatus.active,
                  currentSpeaker: const Omittable('user-2'),
                ),
              ),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(sessionKeeperControllerProvider(session).notifier)
            .acceptTotem();
        return devices;
      }

      test(
        'X13: a mic that does not come on is flagged, not a failure',
        () async {
          final devices = await accept(microphoneStarts: false);

          check(
            devices.controlState.turnedOn,
          ).deepEquals([MediaKind.microphone]);
          check(
            devices.controlState.flagged,
          ).deepEquals([MediaKind.microphone]);
        },
      );

      test('a mic that comes on is not flagged', () async {
        final devices = await accept(microphoneStarts: true);

        check(devices.controlState.flagged).isEmpty();
      });
    });
  });
}
