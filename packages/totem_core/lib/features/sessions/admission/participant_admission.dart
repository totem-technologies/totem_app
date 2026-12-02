import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';

// Only the server can decide a request's outcome. The transport independently
// gates entry on the permissions actually applied to this connection.
enum AdmissionStatus {
  pending,
  approved,
  declined,
  denied,
  expired,
  ended,
  failed,
  cancelled,
}

class ParticipantAdmission {
  ParticipantAdmission({
    required this.transport,
    required this._view,
    required this.load,
    required this.synchronize,
    this.onResume,
  });

  final SessionTransport transport;
  final Future<AdmissionView> Function() load;
  final Future<void> Function() synchronize;
  VoidCallback? onResume;
  AdmissionView _view;
  final _entry = Completer<AdmissionStatus>();
  StreamSubscription<SessionTransportEvent>? _events;
  AppLifecycleListener? _lifecycle;
  Timer? _recovery;
  bool _closed = false;
  bool _refreshing = false;
  bool _refreshAgain = false;
  bool _syncing = false;
  bool _attendanceSynchronized = false;
  bool _approvedForEntry = false;
  bool _lossDelivered = false;
  bool _resolvingDisconnect = false;
  ValueChanged<AdmissionView>? _onAccessLost;
  int _refreshFailures = 0;
  int _syncFailures = 0;
  bool? _lastAccess;

  bool get _connected =>
      transport.connectionState == SessionTransportConnectionState.connected;
  bool get _hasAccess => transport.hasLocalAdmissionAccess;
  bool get _needsSync =>
      _view.state == AdmissionViewState.admitted &&
      (!_attendanceSynchronized || !_hasAccess);
  bool get _needsRecovery =>
      !_entry.isCompleted || _needsSync || _refreshFailures > 0;

  /// Delivers authoritative loss of admission, including across the handoff.
  void listenForAccessLoss(ValueChanged<AdmissionView> callback) {
    if (_closed) return;
    _onAccessLost = callback;
    _deliverAccessLoss();
  }

  void _deliverAccessLoss() {
    final callback = _onAccessLost;
    if (_closed || !_approvedForEntry || _lossDelivered || callback == null) {
      return;
    }
    switch (_view.state) {
      case AdmissionViewState.closed ||
          AdmissionViewState.blocked ||
          AdmissionViewState.notWaiting ||
          AdmissionViewState.waiting:
        _lossDelivered = true;
        callback(_view);
      default:
        break;
    }
  }

  AdmissionStatus get status => switch (_view.state) {
    AdmissionViewState.closed => AdmissionStatus.ended,
    AdmissionViewState.blocked => AdmissionStatus.denied,
    AdmissionViewState.admitted when _hasAccess => AdmissionStatus.approved,
    AdmissionViewState.waiting ||
    AdmissionViewState.admitted => AdmissionStatus.pending,
    _ => switch (_view.reason.value) {
      'declined' => AdmissionStatus.declined,
      'expired' => AdmissionStatus.expired,
      'cancelled' => AdmissionStatus.cancelled,
      _ => AdmissionStatus.failed,
    },
  };

  Future<AdmissionStatus> start() {
    _lastAccess = _hasAccess;
    _events = transport.events.listen(_onEvent);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        onResume?.call();
        refresh();
      },
    );
    if (transport.connectionState ==
        SessionTransportConnectionState.disconnected) {
      unawaited(_resolveDisconnect());
    } else {
      _evaluate();
      if (!_entry.isCompleted) refresh();
    }
    return _entry.future;
  }

  void _onEvent(SessionTransportEvent event) {
    if (_closed) return;
    switch (event) {
      case TransportPacketReceived(:final packet)
          when packet.topic == sessionAdmissionV2Topic:
        refresh();
      case TransportConnectionChanged(reconnected: true):
        _lastAccess = _hasAccess;
        _evaluate();
        refresh();
      case TransportConnectionChanged(
        state: SessionTransportConnectionState.disconnected,
      ):
        _recovery?.cancel();
        _recovery = null;
        if (!_entry.isCompleted) unawaited(_resolveDisconnect());
      case TransportMediaChanged() || TransportParticipantUpdated():
        final access = _hasAccess;
        if (access != _lastAccess) {
          _lastAccess = access;
          _evaluate();
          refresh();
        }
      default:
        break;
    }
  }

  Future<void> _resolveDisconnect() async {
    if (_closed || _entry.isCompleted || _resolvingDisconnect) return;
    _resolvingDisconnect = true;
    try {
      _view = await load();
      if (_closed || _entry.isCompleted) return;
      final outcome = status;
      _entry.complete(
        outcome == AdmissionStatus.pending ? AdmissionStatus.failed : outcome,
      );
    } catch (_) {
      if (!_closed && !_entry.isCompleted) {
        _entry.complete(AdmissionStatus.failed);
      }
    }
  }

  void refresh() {
    if (_closed || !_connected) return;
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    unawaited(() async {
      do {
        _refreshAgain = false;
        try {
          final view = await load();
          if (_closed) break;
          _refreshFailures = 0;
          _view = view;
        } catch (error, stack) {
          if (_closed) break;
          _reportFailure('refresh', ++_refreshFailures, error, stack);
        }
        _evaluate();
      } while (!_closed && _connected && _refreshAgain);
      _refreshing = false;
    }());
  }

  void _evaluate() {
    if (_closed) return;
    final current = status;
    if (!_entry.isCompleted && current != AdmissionStatus.pending) {
      _approvedForEntry = current == AdmissionStatus.approved;
      _entry.complete(current);
    }
    _deliverAccessLoss();
    if (_closed) return;
    if (!_connected || !_needsRecovery) {
      _recovery?.cancel();
      _recovery = null;
      return;
    }
    if (_recovery != null) return;
    if (_needsSync && !_syncing) unawaited(_sync());
    var seconds = 4;
    if (_refreshFailures >= 3 || _syncFailures >= 3) {
      seconds = 16;
    } else if (_refreshFailures >= 2 || _syncFailures >= 2) {
      seconds = 8;
    }
    _recovery = Timer(Duration(seconds: seconds), () {
      _recovery = null;
      _evaluate();
      if (_needsRecovery) refresh();
    });
  }

  Future<void> _sync() async {
    _syncing = true;
    try {
      await synchronize();
      if (_closed) return;
      _attendanceSynchronized = true;
      _syncFailures = 0;
    } catch (error, stack) {
      if (!_closed) _reportFailure('sync', ++_syncFailures, error, stack);
    } finally {
      _syncing = false;
      if (!_closed && !_needsRecovery) {
        _recovery?.cancel();
        _recovery = null;
      }
    }
  }

  void _reportFailure(
    String operation,
    int failures,
    Object error,
    StackTrace stack,
  ) {
    if (failures != 3) return;
    ErrorHandler.report(
      error,
      stackTrace: stack,
      message: 'Participant admission $operation repeatedly failed',
      incidentKey: 'participant-admission:$operation:${error.runtimeType}',
      diagnostics: {
        'feature': 'admission',
        'operation': operation,
        'recovery': 'pending',
      },
    );
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    _onAccessLost = null;
    onResume = null;
    _lifecycle?.dispose();
    _recovery?.cancel();
    unawaited(_events?.cancel());
    if (!_entry.isCompleted) _entry.complete(AdmissionStatus.cancelled);
  }
}
