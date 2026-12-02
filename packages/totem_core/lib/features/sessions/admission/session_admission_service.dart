import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/repositories/keeper_admission_repository.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

/// Session-owned coordinator for Keeper admission; it does not own the UI.
class SessionAdmissionService extends ChangeNotifier {
  SessionAdmissionService(this.ref, this.session, {this.now});

  final Ref ref;
  final SessionController session;
  final DateTime Function()? now;

  AdmissionSnapshot? _snapshot;
  AdmissionSnapshot? get snapshot =>
      mounted && !_disconnecting && _authorityCurrent && _isKeeper
      ? _snapshot
      : null;

  List<AdmissionEntry> get requests =>
      List.unmodifiable(snapshot?.waiting ?? const <AdmissionEntry>[]);
  List<AdmissionEntry> get declined => List.unmodifiable(
    snapshot?.permanentlyDeclined ?? const <AdmissionEntry>[],
  );
  bool get approvalRequired => snapshot?.approvalRequired ?? true;
  Set<String> get admittedIdentities =>
      Set.unmodifiable(snapshot?.admitted ?? const <String>{});
  Set<String>? get serverDataRecipients => snapshot?.admitted.toSet();

  bool _busy = false;
  bool get busy => _busy;
  String? error;
  bool _closed = false;
  bool _disconnecting = false;
  bool get mounted => !_closed;

  Future<void> _queue = Future.value();
  Future<void> get synchronized => _queue;
  int _generation = 0;
  bool _refreshQueued = false;
  bool _refreshAgain = false;
  Timer? _refreshTimer;
  Future<void>? _closing;
  bool _authorityObserved = false;
  SessionTransport? _authorityRoom;
  String? _authorityKeeper;
  String? _authorityLocal;

  bool get _isKeeper =>
      session.transport?.localIdentity ==
      session.admissionState.roomState.keeper;
  bool get _authorityCurrent =>
      _authorityObserved &&
      identical(session.transport, _authorityRoom) &&
      session.admissionState.roomState.keeper == _authorityKeeper &&
      session.transport?.localIdentity == _authorityLocal;

  KeeperAdmissionRepository get _repository =>
      ref.read(keeperAdmissionRepositoryProvider);
  String get _slug => session.options.sessionSlug;

  bool _current(int generation, SessionTransport room, String keeper) =>
      !_observeAuthority() &&
      mounted &&
      !_disconnecting &&
      generation == _generation &&
      identical(session.transport, room) &&
      session.admissionState.roomState.keeper == keeper &&
      session.admissionState.connectionState == RoomConnectionState.connected &&
      session.session?.ended != true;

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  void _notify() {
    if (mounted) notifyListeners();
  }

  void _clearSnapshot() {
    _snapshot = null;
    session.updateAdmittedMediaRecipients(const {});
  }

  bool _observeAuthority() {
    if (!mounted || _disconnecting) return false;
    final room = session.transport;
    final keeper = session.admissionState.roomState.keeper;
    final local = room?.localIdentity;
    final changed =
        _authorityObserved &&
        (!identical(room, _authorityRoom) ||
            keeper != _authorityKeeper ||
            local != _authorityLocal);
    _authorityObserved = true;
    _authorityRoom = room;
    _authorityKeeper = keeper;
    _authorityLocal = local;
    if (changed) {
      _generation++;
      _refreshQueued = false;
      _clearSnapshot();
      _busy = false;
    }
    return changed;
  }

  void sync() {
    final changed = _observeAuthority();
    if (changed) _notify();
    if (!mounted || _disconnecting || _refreshTimer != null) return;
    _refreshTimer = Timer(const Duration(milliseconds: 100), () {
      _refreshTimer = null;
      if (_refreshQueued) {
        _refreshAgain = true;
        return;
      }
      _refreshQueued = true;
      final generation = _generation;
      unawaited(
        _enqueue(() async {
          try {
            if (generation != _generation || !mounted || _disconnecting) return;
            await _refresh(generation);
          } catch (failure) {
            if (mounted && generation == _generation) {
              _clearSnapshot();
              error = 'Could not refresh admission: $failure';
              _notify();
            }
          } finally {
            _refreshQueued = false;
            if (_refreshAgain && mounted && !_disconnecting) {
              _refreshAgain = false;
              sync();
            }
          }
        }),
      );
    });
  }

  Future<void> _refresh(int generation) async {
    final room = session.transport;
    if (room == null ||
        !mounted ||
        _disconnecting ||
        generation != _generation ||
        session.admissionState.connectionState !=
            RoomConnectionState.connected ||
        session.session?.ended == true) {
      _clearSnapshot();
      _notify();
      return;
    }
    final keeper = session.admissionState.roomState.keeper;
    if (keeper.isEmpty || !_current(generation, room, keeper)) {
      _clearSnapshot();
      throw StateError('Room Keeper is not synchronized');
    }
    if (room.localIdentity != keeper) {
      _clearSnapshot();
      error = null;
      _notify();
      return;
    }
    final data = await _repository.snapshot(sessionSlug: _slug);
    if (!_current(generation, room, keeper)) return;
    _snapshot = data;
    session.updateAdmittedMediaRecipients(data.admitted.toSet());
    error = null;
    _notify();
  }

  Future<void> _refreshAfterMutation(
    int generation,
    SessionTransport room,
    String keeper,
    Object? mutationFailure,
  ) async {
    Object? refreshFailure;
    try {
      if (_current(generation, room, keeper)) await _refresh(generation);
    } catch (failure) {
      refreshFailure = failure;
    }
    if (!_current(generation, room, keeper)) return;
    error = switch ((mutationFailure, refreshFailure)) {
      (final failure?, final refresh?) =>
        'Could not update admission: $failure; could not refresh admission: $refresh',
      (final failure?, null) => 'Could not update admission: $failure',
      (null, final refresh?) => 'Could not refresh admission: $refresh',
      (null, null) => null,
    };
    _notify();
  }

  Future<bool> _runKeeperAction(Future<void> Function() action) async {
    if (_observeAuthority()) _notify();
    final generation = _generation;
    final room = session.transport;
    final keeper = session.admissionState.roomState.keeper;
    if (room == null ||
        !_current(generation, room, keeper) ||
        room.localIdentity != keeper) {
      error = 'Only the current Keeper can change admission.';
      _notify();
      return false;
    }
    _busy = true;
    error = null;
    _notify();
    var executed = false;
    try {
      return await _enqueue(() async {
        if (!_current(generation, room, keeper) ||
            room.localIdentity != keeper) {
          return false;
        }
        executed = true;
        Object? failure;
        try {
          await action();
        } catch (exception) {
          failure = exception;
        }
        await _refreshAfterMutation(generation, room, keeper, failure);
        return executed &&
            failure == null &&
            _current(generation, room, keeper) &&
            error == null;
      });
    } finally {
      if (mounted && generation == _generation) {
        _busy = false;
        _notify();
      }
    }
  }

  Future<void> decide(
    AdmissionEntry entry,
    AdmissionDecisionInputDecision decision,
  ) async {
    final requestIds = _snapshot?.waiting
        .where((request) => request.requestId == entry.requestId)
        .map((request) => request.requestId)
        .toList(growable: false);
    if (requestIds == null || requestIds.isEmpty) {
      error = 'This request is no longer waiting';
      _notify();
      return;
    }
    await _runKeeperAction(
      () => _repository.decide(
        sessionSlug: _slug,
        requestIds: requestIds,
        decision: decision,
      ),
    );
  }

  Future<bool> admitAll() {
    final requestIds = _snapshot?.waiting
        .map((entry) => entry.requestId)
        .toList();
    if (requestIds == null || requestIds.isEmpty) return Future.value(false);
    return _runKeeperAction(
      () => _repository.decide(
        sessionSlug: _slug,
        requestIds: requestIds,
        decision: AdmissionDecisionInputDecision.approve,
      ),
    );
  }

  Future<void> setApprovalRequired(bool value) async {
    await _runKeeperAction(
      () => _repository.setApprovalRequired(
        sessionSlug: _slug,
        approvalRequired: value,
      ),
    );
  }

  Future<void> allow(AdmissionEntry entry) async {
    final matches = _snapshot?.permanentlyDeclined.where(
      (request) => request.requestId == entry.requestId,
    );
    if (matches == null || matches.isEmpty) {
      error = 'Participant is no longer permanently declined';
      _notify();
      return;
    }
    await _runKeeperAction(
      () => _repository.decide(
        sessionSlug: _slug,
        requestIds: [matches.first.requestId],
        decision: AdmissionDecisionInputDecision.allow,
      ),
    );
  }

  Future<void> cancel(AdmissionEntry entry) async {
    final requestId = _snapshot?.waiting
        .where((request) => request.requestId == entry.requestId)
        .map((request) => request.requestId)
        .toList(growable: false);
    if (requestId == null || requestId.isEmpty) {
      error = 'This request is no longer waiting';
      _notify();
      return;
    }
    await _runKeeperAction(
      () => _repository.cancel(sessionSlug: _slug, requestId: requestId.single),
    );
  }

  Future<void> synchronize({String? identity}) async {
    await _runKeeperAction(
      () => _repository.sync(sessionSlug: _slug, identity: identity),
    );
  }

  void handleTransportEvent(SessionTransportEvent event) {
    if (event is TransportParticipantChanged) return;
    if (event is TransportConnectionChanged ||
        event is TransportMetadataChanged ||
        (event is TransportPacketReceived &&
            event.packet.topic == SessionCommunicationTopics.admission.topic)) {
      sync();
    }
  }

  Future<void> disconnect() async {
    if (!mounted || _disconnecting) return;
    _disconnecting = true;
    _generation++;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    _refreshQueued = false;
    _refreshAgain = false;
    _clearSnapshot();
    _busy = false;
    _notify();
    await _queue;
    if (mounted) _disconnecting = false;
  }

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    if (!mounted) return;
    _closed = true;
    _generation++;
    _refreshTimer?.cancel();
    _refreshTimer = null;
    await _queue;
    super.dispose();
  }
}
