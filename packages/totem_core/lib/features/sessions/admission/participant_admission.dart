import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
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
  bool _synchronized = false;
  bool? _lastAccess;

  bool get _connected =>
      transport.connectionState == SessionTransportConnectionState.connected;
  bool get _hasAccess =>
      transport.participants.any((p) => p.isLocal && p.canExchangeMedia);

  AdmissionStatus get status => switch (_view.state) {
    AdmissionViewState.closed => AdmissionStatus.ended,
    AdmissionViewState.blocked => AdmissionStatus.denied,
    AdmissionViewState.admitted when _connected && _hasAccess =>
      AdmissionStatus.approved,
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
      _entry.complete(AdmissionStatus.failed);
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
        _evaluate();
        refresh();
      case TransportConnectionChanged(
        state: SessionTransportConnectionState.disconnected,
      ):
        if (!_entry.isCompleted) _entry.complete(AdmissionStatus.failed);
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
          if (!_closed) _view = view;
        } catch (_) {
          // A missed invalidation or transient failure is recovered while waiting.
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
      _entry.complete(current);
    }
    final needsSync =
        _view.state == AdmissionViewState.admitted && !_synchronized;
    if (needsSync && _connected && !_syncing) {
      _syncing = true;
      unawaited(() async {
        try {
          await synchronize();
          if (!_closed) _synchronized = true;
        } catch (_) {
          // LiveKit may not yet report this participant as ACTIVE.
        } finally {
          _syncing = false;
          if (_synchronized && _entry.isCompleted) {
            _recovery?.cancel();
            _recovery = null;
          }
        }
      }());
    }
    if (!_entry.isCompleted || needsSync) {
      _recovery ??= Timer(const Duration(seconds: 4), () {
        _recovery = null;
        _evaluate();
        if (!_entry.isCompleted ||
            (!_synchronized && _view.state == AdmissionViewState.admitted)) {
          refresh();
        }
      });
    } else {
      _recovery?.cancel();
      _recovery = null;
    }
  }

  void dispose() {
    if (_closed) return;
    _closed = true;
    _lifecycle?.dispose();
    _recovery?.cancel();
    unawaited(_events?.cancel());
    if (!_entry.isCompleted) _entry.complete(AdmissionStatus.cancelled);
  }
}
