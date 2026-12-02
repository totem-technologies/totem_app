import 'dart:async';
import 'dart:math' as math;

import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/admission_status.dart';
import 'package:totem_core/features/sessions/admission/server_admission_connection.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';

export 'package:totem_core/features/sessions/admission/admission_status.dart';
export 'package:totem_core/features/sessions/admission/server_admission_connection.dart';

/// Observes server admission for a participant using an externally owned room.
class ServerParticipantAdmission {
  ServerParticipantAdmission({
    required this.apiService,
    required this.sessionSlug,
    required this.connection,
    required JoinResponse initial,
    DateTime Function()? now,
  }) : _snapshot = initial.admission,
       _now = now ?? DateTime.now;

  static const _maxRetryAttempts = 5;

  final ClientApi apiService;
  final String sessionSlug;
  final ServerAdmissionConnection connection;
  final DateTime Function() _now;

  final _changes = StreamController<AdmissionStatus>.broadcast();
  AdmissionView? _snapshot;
  Object? _error;
  AdmissionStatus? _terminalOverride;
  AdmissionStatus _emittedStatus = AdmissionStatus.idle;
  StreamSubscription<ServerAdmissionConnectionEvent>? _subscription;
  Timer? _retry;
  Timer? _expiry;
  Future<void>? _refreshing;
  Future<void>? _syncing;
  Future<void>? _disposing;
  bool _started = false;
  bool _disposed = false;
  bool _cancelling = false;
  bool _refreshQueued = false;
  int _generation = 0;
  int _failures = 0;

  AdmissionStatus get status =>
      _started ? _deriveStatus() : AdmissionStatus.idle;
  AdmissionView? get snapshot => _snapshot;
  Object? get error => _error;
  Stream<AdmissionStatus> get changes => _changes.stream;
  bool get _terminal => switch (status) {
    AdmissionStatus.denied ||
    AdmissionStatus.cancelled ||
    AdmissionStatus.expired ||
    AdmissionStatus.ended ||
    AdmissionStatus.failed => true,
    _ => false,
  };

  Future<void> start() async {
    _ensureAlive();
    if (_started) return;
    _started = true;
    _subscription = connection.admissionEvents.listen(_onEvent);
    _scheduleExpiry(_snapshot);
    _emitStatusIfChanged();
    unawaited(refresh());
    if (_snapshot?.state == AdmissionViewState.admitted &&
        connection.isConnected) {
      unawaited(_syncIfAdmitted());
    }
  }

  Future<void> refresh() {
    _ensureAlive();
    if (!_started || _terminal || _cancelling) return Future.value();
    final existing = _refreshing;
    if (existing != null) {
      _refreshQueued = true;
      return existing.then((_) async {
        if (!_refreshQueued || !_valid(_generation) || _cancelling) return;
        _refreshQueued = false;
        await refresh();
      });
    }
    final generation = _generation;
    final future = _refreshLoop(generation);
    _refreshing = future;
    future.whenComplete(() {
      if (identical(_refreshing, future)) _refreshing = null;
    });
    return future;
  }

  Future<void> _refreshLoop(int generation) async {
    do {
      _refreshQueued = false;
      try {
        final previousState = _snapshot?.state;
        final view = await getMyAdmission(apiService, sessionSlug: sessionSlug);
        if (!_valid(generation)) return;
        _snapshot = view;
        _error = null;
        _retry?.cancel();
        _retry = null;
        _scheduleExpiry(view);
        _emitStatusIfChanged();
        if (status == AdmissionStatus.approved) {
          _failures = 0;
        } else if (status == AdmissionStatus.pending) {
          _scheduleRetry(
            sync:
                _snapshot?.state == AdmissionViewState.admitted &&
                connection.isConnected,
          );
        }
        if (previousState != AdmissionViewState.admitted &&
            view.state == AdmissionViewState.admitted) {
          unawaited(_syncIfAdmitted());
        }
      } catch (error) {
        if (!_valid(generation)) return;
        _error = error;
        _emitStatusIfChanged();
        _scheduleRetry();
      }
    } while (_refreshQueued && _valid(generation));
  }

  AdmissionStatus _deriveStatus() {
    if (_disposed) return AdmissionStatus.idle;
    if (_terminalOverride case final override?) return override;
    final view = _snapshot;
    if (view == null) return AdmissionStatus.pending;
    final state = view.state;
    final reason = view.reason.value;
    if (state == AdmissionViewState.closed) {
      return reason == 'cancelled'
          ? AdmissionStatus.cancelled
          : AdmissionStatus.ended;
    }
    if (view.expiresAt.value case final expiresAt?
        when !expiresAt.isAfter(_now())) {
      return AdmissionStatus.expired;
    }
    if (state == AdmissionViewState.blocked) {
      return switch (reason) {
        'not_eligible' ||
        'banned' ||
        'permanently_declined' => AdmissionStatus.denied,
        _ => AdmissionStatus.pending,
      };
    }
    if (state == AdmissionViewState.notWaiting) {
      return switch (reason) {
        'expired' => AdmissionStatus.expired,
        'cancelled' => AdmissionStatus.cancelled,
        'declined' || 'revoked' => AdmissionStatus.denied,
        _ => AdmissionStatus.pending,
      };
    }
    if (state == AdmissionViewState.admitted) {
      return connection.isConnected && connection.hasMediaPermissions
          ? AdmissionStatus.approved
          : AdmissionStatus.pending;
    }
    return AdmissionStatus.pending;
  }

  void _emitStatusIfChanged() {
    if (_disposed || !_started) return;
    final current = status;
    if (_emittedStatus == current) return;
    _emittedStatus = current;
    if (_terminal) {
      _retry?.cancel();
      _expiry?.cancel();
    }
    _changes.add(current);
  }

  Future<void> _syncIfAdmitted() {
    _ensureAlive();
    if (!_started ||
        _terminal ||
        _cancelling ||
        !connection.isConnected ||
        _snapshot?.state != AdmissionViewState.admitted) {
      return Future.value();
    }
    final existing = _syncing;
    if (existing != null) return existing;
    final generation = _generation;
    final future = _syncLoop(generation);
    _syncing = future;
    future.whenComplete(() {
      if (identical(_syncing, future)) _syncing = null;
    });
    return future;
  }

  Future<void> _syncLoop(int generation) async {
    try {
      await syncAdmission(apiService, sessionSlug: sessionSlug);
      if (!_valid(generation)) return;
      _error = null;
      await refresh();
    } catch (error) {
      if (!_valid(generation)) return;
      _error = error;
      _scheduleRetry(sync: true);
    }
  }

  void _scheduleRetry({bool sync = false}) {
    if (_disposed ||
        _terminal ||
        _failures >= _maxRetryAttempts ||
        _retry?.isActive == true) {
      return;
    }
    final seconds = math.min(60, 2 * (1 << math.min(_failures, 5)));
    _failures++;
    _retry = Timer(Duration(seconds: seconds), () {
      _retry = null;
      if (!_valid(_generation)) return;
      if (sync) {
        unawaited(_syncIfAdmitted());
      } else {
        unawaited(refresh());
      }
    });
  }

  void _scheduleExpiry(AdmissionView? view) {
    _expiry?.cancel();
    final expiresAt = view?.expiresAt.value;
    if (view?.state != AdmissionViewState.waiting || expiresAt == null) return;
    final remaining = expiresAt.difference(_now());
    if (remaining <= Duration.zero) {
      _emitStatusIfChanged();
      return;
    }
    _expiry = Timer(remaining, () {
      _expiry = null;
      final current = _snapshot;
      if (!_disposed &&
          current?.state == AdmissionViewState.waiting &&
          current?.expiresAt.value == expiresAt &&
          !expiresAt.isAfter(_now())) {
        _emitStatusIfChanged();
      }
    });
  }

  void _onEvent(ServerAdmissionConnectionEvent event) {
    if (_disposed || _terminal || _cancelling) return;
    if (event == ServerAdmissionConnectionEvent.reconnected ||
        event == ServerAdmissionConnectionEvent.permissionsChanged) {
      _failures = 0;
      _retry?.cancel();
      _retry = null;
    }
    if (event == ServerAdmissionConnectionEvent.terminated) {
      _error = StateError('Admission connection was lost');
      _terminalOverride = AdmissionStatus.failed;
      _emitStatusIfChanged();
      return;
    }
    if (event == ServerAdmissionConnectionEvent.permissionsChanged ||
        event == ServerAdmissionConnectionEvent.reconnected ||
        event == ServerAdmissionConnectionEvent.disconnected) {
      _emitStatusIfChanged();
    }
    unawaited(_refreshAfterEvent(event));
  }

  Future<void> _refreshAfterEvent(ServerAdmissionConnectionEvent event) async {
    final generation = _generation;
    await refresh();
    if (!_valid(generation) ||
        _error != null ||
        _snapshot?.state != AdmissionViewState.admitted) {
      return;
    }
    if (event == ServerAdmissionConnectionEvent.reconnected ||
        (event == ServerAdmissionConnectionEvent.permissionsChanged &&
            !connection.hasMediaPermissions)) {
      await _syncIfAdmitted();
    }
  }

  Future<void> cancel() async {
    _ensureAlive();
    if (_terminal || _cancelling) return;
    final view = _snapshot;
    if (view?.state != AdmissionViewState.waiting) {
      throw StateError('No waiting admission request is available to cancel');
    }
    final requestId = view?.requestId.value;
    if (requestId == null || requestId.isEmpty) {
      throw StateError('No admission request ID is available to cancel');
    }
    final generation = ++_generation;
    _refreshing = null;
    _syncing = null;
    _refreshQueued = false;
    _cancelling = true;
    _retry?.cancel();
    _expiry?.cancel();
    try {
      await cancelAdmission(
        apiService,
        sessionSlug: sessionSlug,
        requestId: requestId,
      );
      if (!_valid(generation)) return;
      _terminalOverride = AdmissionStatus.cancelled;
      _emitStatusIfChanged();
    } catch (error) {
      if (_valid(generation)) {
        _error = error;
        _scheduleExpiry(_snapshot);
        _emitStatusIfChanged();
        _scheduleRetry();
      }
      rethrow;
    } finally {
      _cancelling = false;
      _emitStatusIfChanged();
    }
  }

  bool _valid(int generation) =>
      !_disposed && !_terminal && generation == _generation;

  void _ensureAlive() {
    if (_disposed) throw StateError('Admission has been disposed');
  }

  Future<void> dispose() => _disposing ??= _dispose();

  Future<void> _dispose() async {
    _disposed = true;
    _generation++;
    _retry?.cancel();
    _expiry?.cancel();
    await _subscription?.cancel();
    await connection.dispose();
    await _changes.close();
  }
}
