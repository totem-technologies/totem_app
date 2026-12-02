import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';
import 'package:totem_core/features/sessions/controllers/core/session_runtime.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/features/sessions/services/session_commands.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

typedef _Authority = ({
  SessionTransport? room,
  String keeper,
  String? local,
  SessionAttempt? attempt,
  Object token,
});

/// Session-owned coordinator for Keeper admission; it does not own the UI.
class SessionAdmissionService extends ChangeNotifier {
  SessionAdmissionService(this.ref, this.session);

  final Ref ref;
  final SessionController session;
  ClientApi get _api => ref.read(apiServiceProvider);
  String get _slug => session.options.sessionSlug;
  bool get mounted => !_closed;
  bool get busy => _command != null && _isCurrent(_commandAuthority!);

  AdmissionSnapshot? _snapshot;
  _Authority? _snapshotAuthority;
  _Authority? _observedAuthority;
  AdmissionSnapshot? get snapshot {
    final owner = _snapshotAuthority;
    return mounted &&
            !_disconnecting &&
            owner != null &&
            _keeper(owner) &&
            (owner.attempt?.isCurrent ?? true) &&
            _same(owner, _authorityNow)
        ? _snapshot
        : null;
  }

  List<AdmissionEntry> get requests =>
      List.unmodifiable(snapshot?.waiting ?? const <AdmissionEntry>[]);
  List<AdmissionEntry> get declined => List.unmodifiable(
    snapshot?.permanentlyDeclined ?? const <AdmissionEntry>[],
  );
  bool get approvalRequired => snapshot?.approvalRequired ?? true;
  Set<String> get admittedIdentities =>
      Set.unmodifiable(snapshot?.admitted ?? const <String>{});

  String? error;
  bool _closed = false;
  bool _disconnecting = false;
  bool _refreshAgain = false;
  Future<bool>? _command;
  _Authority? _commandAuthority;
  Future<void>? _refreshing;
  Future<void>? _closing;

  late final _commands = SessionCommandGate(() {
    final authority = _authorityNow;
    return () => _isCurrent(authority);
  });

  _Authority get _authorityNow {
    final current = (
      room: session.transport,
      keeper: session.admissionState.roomState.keeper,
      local: session.transport?.localIdentity,
      attempt: session.activeAttempt,
      token: Object(),
    );
    final previous = _observedAuthority;
    if (previous == null || !_sameState(previous, current)) {
      _observedAuthority = current;
      if (previous != null) {
        _snapshot = null;
        _snapshotAuthority = null;
      }
    }
    return _observedAuthority!;
  }

  bool _same(_Authority a, _Authority b) => identical(a.token, b.token);
  bool _sameState(_Authority a, _Authority b) =>
      identical(a.room, b.room) &&
      a.keeper == b.keeper &&
      a.local == b.local &&
      identical(a.attempt, b.attempt);
  bool _keeper(_Authority authority) =>
      authority.room != null && authority.local == authority.keeper;

  bool _isCurrent(_Authority authority) {
    if (_observeAuthority()) _notify();
    return mounted &&
        !_disconnecting &&
        _same(authority, _authorityNow) &&
        (authority.attempt?.isCurrent ?? true) &&
        session.admissionState.connectionState ==
            RoomConnectionState.connected &&
        session.session?.ended != true;
  }

  bool _observeAuthority() {
    final previous = _observedAuthority;
    final current = _authorityNow;
    return previous != null && !_same(previous, current);
  }

  void _notify() {
    if (mounted) notifyListeners();
  }

  void sync() {
    if (_observeAuthority()) _notify();
    if (!mounted || _disconnecting) return;
    if (_refreshing != null) {
      _refreshAgain = true;
      return;
    }
    unawaited(
      _refresh().catchError((Object failure) {
        if (mounted && !_disconnecting) {
          error = 'Could not refresh admission: $failure';
          _notify();
        }
      }),
    );
  }

  Future<void> _refresh({bool force = false}) async {
    final active = _refreshing;
    if (active != null) {
      if (!force) {
        _refreshAgain = true;
        await active;
        return;
      }
      await active;
    }
    final flight = _refreshLoop();
    _refreshing = flight;
    try {
      await flight;
    } finally {
      if (identical(_refreshing, flight)) _refreshing = null;
    }
  }

  Future<void> _refreshLoop() async {
    do {
      _refreshAgain = false;
      await _loadSnapshot(_authorityNow);
    } while (_refreshAgain && mounted && !_disconnecting);
  }

  Future<void> _loadSnapshot(_Authority authority) async {
    if (!_isCurrent(authority) || !_keeper(authority)) {
      _snapshot = null;
      _snapshotAuthority = null;
      _notify();
      return;
    }
    final data = await getAdmissionSnapshot(_api, sessionSlug: _slug);
    if (!_isCurrent(authority)) return;
    _snapshot = data;
    _snapshotAuthority = authority;
    error = null;
    _notify();
  }

  Future<bool> _runKeeperAction(Future<void> Function() action) async {
    if (_command != null) return false;
    final authority = _authorityNow;
    if (!_isCurrent(authority) || !_keeper(authority)) {
      error = 'Only the current Keeper can change admission.';
      _notify();
      return false;
    }
    _commandAuthority = authority;
    final command = _commands.run((current) async {
      Object? failure;
      try {
        await action();
      } catch (exception) {
        failure = exception;
      }
      Object? refreshFailure;
      try {
        if (current()) await _refresh(force: true);
      } catch (exception) {
        refreshFailure = exception;
      }
      if (!current()) return false;
      error = switch ((failure, refreshFailure)) {
        (final actionError?, final refreshError?) =>
          'Could not update admission: $actionError; could not refresh admission: $refreshError',
        (final actionError?, null) =>
          'Could not update admission: $actionError',
        (null, final refreshError?) =>
          'Could not refresh admission: $refreshError',
        (null, null) => null,
      };
      _notify();
      return failure == null && current() && error == null;
    });
    _command = command;
    error = null;
    _notify();
    try {
      return await command;
    } on SessionCommandException {
      return false;
    } finally {
      if (identical(_command, command)) {
        _command = null;
        _commandAuthority = null;
        _notify();
      }
    }
  }

  String? _selectedId(List<AdmissionEntry>? entries, String id) {
    for (final entry in entries ?? const <AdmissionEntry>[]) {
      if (entry.requestId == id) return entry.requestId;
    }
    return null;
  }

  Future<void> _decideEntry(
    List<AdmissionEntry>? entries,
    AdmissionEntry entry,
    AdmissionDecisionInputDecision decision,
    String missingMessage,
  ) async {
    final id = _selectedId(entries, entry.requestId);
    if (id == null) {
      error = missingMessage;
      _notify();
      return;
    }
    await _runKeeperAction(
      () => decideAdmission(
        _api,
        sessionSlug: _slug,
        requestIds: [id],
        decision: decision,
      ),
    );
  }

  Future<void> decide(
    AdmissionEntry entry,
    AdmissionDecisionInputDecision decision,
  ) => _decideEntry(
    _snapshot?.waiting,
    entry,
    decision,
    'This request is no longer waiting',
  );

  Future<bool> admitAll() {
    final ids = _snapshot?.waiting.map((entry) => entry.requestId).toList();
    if (ids == null || ids.isEmpty) return Future.value(false);
    return _runKeeperAction(
      () => decideAdmission(
        _api,
        sessionSlug: _slug,
        requestIds: ids,
        decision: AdmissionDecisionInputDecision.approve,
      ),
    );
  }

  Future<void> setApprovalRequired(bool value) => _runKeeperAction(
    () => updateAdmissionSettings(
      _api,
      sessionSlug: _slug,
      approvalRequired: value,
    ),
  );

  Future<void> allow(AdmissionEntry entry) => _decideEntry(
    _snapshot?.permanentlyDeclined,
    entry,
    AdmissionDecisionInputDecision.allow,
    'Participant is no longer permanently declined',
  );

  void handleTransportEvent(SessionTransportEvent event) {
    if (event is TransportParticipantChanged) return;
    if (event is TransportConnectionChanged ||
        event is TransportMetadataChanged ||
        (event is TransportPacketReceived &&
            event.packet.topic == SessionCommunicationTopics.admission.topic)) {
      sync();
    }
  }

  Future<void> get synchronized async {
    await _refreshing;
    await _command;
  }

  Future<void> disconnect() async {
    if (!mounted || _disconnecting) return;
    _disconnecting = true;
    _refreshAgain = false;
    _snapshot = null;
    _snapshotAuthority = null;
    _notify();
    await synchronized;
    if (mounted) _disconnecting = false;
  }

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    if (!mounted) return;
    _closed = true;
    _commands.dispose();
    await synchronized;
    super.dispose();
  }
}
