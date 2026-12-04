import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

/// Keeper admission state retained by the session, not by its panels.
class SessionAdmissionService extends ChangeNotifier {
  SessionAdmissionService(this.ref, this.session, {this._now = DateTime.now});

  final Ref ref;
  final SessionController session;
  final DateTime Function() _now;
  Timer? _expirationRefresh;
  SessionRepository get _repository => SessionRepository(ref);
  String get _slug => session.options.sessionSlug;
  AdmissionSnapshot? snapshot;
  Object? error;
  bool loading = false;
  bool busy = false;
  bool _closed = false;
  bool _refreshRequested = false;
  int _generation = 0;
  SessionTransport? _authority;

  bool get mounted => !_closed && ref.mounted;
  bool get approvalRequired => snapshot?.approvalRequired ?? true;
  List<AdmissionEntry> get requests => snapshot?.waiting ?? const [];

  SessionTransport? get _keeperConnection {
    if (!mounted ||
        !session.runtime.acceptsEvents ||
        session.admissionState.roomState.status == RoomStatus.ended ||
        session.session?.ended == true ||
        !session.isCurrentUserKeeper()) {
      return null;
    }
    final keeper = session.admissionState.roomState.keeper;
    final connection = session.transport;
    return keeper.isNotEmpty &&
            connection?.localIdentity == keeper &&
            connection?.connectionState !=
                SessionTransportConnectionState.disconnected
        ? connection
        : null;
  }

  void sync() {
    if (!mounted) return;
    final connection = _keeperConnection;
    if (!identical(connection, _authority)) _clear(connection);
    if (connection?.connectionState !=
        SessionTransportConnectionState.connected) {
      return;
    }
    _refreshRequested = true;
    if (!loading) unawaited(_refresh());
  }

  void _clear(SessionTransport? authority, {Object? failure}) {
    _expirationRefresh?.cancel();
    _expirationRefresh = null;
    _authority = authority;
    _generation++;
    _refreshRequested = false;
    snapshot = null;
    error = failure;
    busy = false;
    loading = false;
    if (mounted) notifyListeners();
  }

  bool _current(int generation) =>
      mounted &&
      _generation == generation &&
      identical(_authority, _keeperConnection);

  Future<void> _refresh() async {
    final generation = _generation;
    loading = true;
    notifyListeners();
    do {
      _refreshRequested = false;
      try {
        final result = await _repository.getAdmission(_slug);
        if (!_current(generation)) return;
        snapshot = result;
        error = null;
      } catch (failure) {
        if (!_current(generation)) return;
        _setError(failure);
      }
    } while (_refreshRequested);
    if (_current(generation)) {
      loading = false;
      _scheduleExpirationRefresh();
      notifyListeners();
    }
  }

  void _scheduleExpirationRefresh() {
    _expirationRefresh?.cancel();
    _expirationRefresh = null;
    DateTime? nearest;
    for (final request in requests) {
      final expiresAt = request.expiresAt.value;
      if (expiresAt != null &&
          (nearest == null || expiresAt.isBefore(nearest))) {
        nearest = expiresAt;
      }
    }
    if (nearest == null) return;
    final remaining = nearest.difference(_now());
    // The server may still consider this request valid (clock skew), or the
    // refresh may have failed. Recheck without spinning on a past deadline.
    _expirationRefresh = Timer(
      remaining > Duration.zero ? remaining : const Duration(seconds: 30),
      sync,
    );
  }

  void handleTransportEvent(SessionTransportEvent event) {
    switch (event) {
      case TransportPacketReceived(:final packet)
          when packet.topic == sessionAdmissionV2Topic:
      case TransportConnectionChanged(reconnected: true):
      case TransportConnectionChanged(
        state: SessionTransportConnectionState.disconnected,
      ):
        sync();
      default:
        break;
    }
  }

  Future<void> updateSettings(bool required) async {
    await _mutate(() => _repository.updateAdmissionSettings(_slug, required));
  }

  Future<void> decide(AdmissionEntry entry, bool approve) async {
    await _decide([
      entry,
    ], approve ? AdmissionAction.approve : AdmissionAction.decline);
  }

  Future<void> declinePermanently(AdmissionEntry entry) async {
    await _decide([entry], AdmissionAction.permanentlyDecline);
  }

  Future<void> allow(AdmissionEntry entry) async {
    await _decide([entry], AdmissionAction.allow);
  }

  Future<bool> admitAll() => _decide(requests, AdmissionAction.approve);

  Future<bool> _decide(List<AdmissionEntry> entries, AdmissionAction action) =>
      entries.isEmpty
      ? Future.value(true)
      : _mutate(
          () => _repository.decideAdmission(
            _slug,
            AdmissionDecisionInput(
              requestIds: entries.map((entry) => entry.requestId).toList(),
              decision: action,
            ),
          ),
        );

  Future<bool> _mutate(Future<void> Function() operation) async {
    final generation = _generation;
    if (!_current(generation) ||
        snapshot == null ||
        loading ||
        busy ||
        _authority?.connectionState !=
            SessionTransportConnectionState.connected) {
      return false;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      await operation();
      return _current(generation);
    } catch (failure) {
      if (_current(generation)) _setError(failure);
      return false;
    } finally {
      if (_current(generation)) {
        busy = false;
        notifyListeners();
        sync();
      }
    }
  }

  void _setError(Object failure) {
    if (failure is AppAuthException ||
        failure is ApiError &&
            (failure.statusCode == 401 || failure.statusCode == 403)) {
      // Fence off any in-flight response started before access was denied.
      _clear(_authority, failure: failure);
    } else {
      error = failure;
    }
  }

  void disconnect() => _clear(null);

  Future<void> close() async {
    if (_closed) return;
    _clear(null);
    _closed = true;
    super.dispose();
  }
}
