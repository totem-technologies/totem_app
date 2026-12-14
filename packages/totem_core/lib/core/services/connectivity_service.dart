import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/shared/logger.dart';

export 'package:connectivity_plus/connectivity_plus.dart'
    show ConnectivityResult;

part 'connectivity_service.g.dart';

const _offlineConfirmationDelay = Duration(milliseconds: 500);

bool isOfflineConnectivity(List<ConnectivityResult> results) {
  return results.isEmpty ||
      results.every((result) => result == ConnectivityResult.none);
}

Future<bool?> _readOfflineStatus(Connectivity connectivity) async {
  try {
    return isOfflineConnectivity(await connectivity.checkConnectivity());
  } catch (error, stackTrace) {
    logger.d(
      'Failed to get the current connectivity status',
      error: error,
      stackTrace: stackTrace,
    );
    return null;
  }
}

Future<bool> checkIsOffline(Connectivity connectivity) async {
  return await _readOfflineStatus(connectivity) ?? false;
}

@Riverpod(keepAlive: true)
Connectivity connectivity(Ref ref) {
  return Connectivity();
}

@Riverpod(keepAlive: true)
Stream<bool> isOffline(Ref ref) {
  final connectivity = ref.watch(connectivityProvider);
  final controller = StreamController<bool>();
  Timer? offlineConfirmationTimer;
  bool offlineConfirmationCancelled = false;
  var offlineConfirmationRunning = false;
  var offlineConfirmationPending = false;
  Future<void>? activeCheck;
  var activeCheckInvalidated = false;
  var refreshPending = false;
  bool? lastValue;
  var disposed = false;

  void emit(bool value) {
    if (disposed || value == lastValue) return;
    lastValue = value;
    controller.add(value);
  }

  void cancelOfflineConfirmation() {
    offlineConfirmationCancelled = true;
    offlineConfirmationPending = false;
    offlineConfirmationTimer?.cancel();
    offlineConfirmationTimer = null;
  }

  late Future<void> Function() confirmOffline;

  void scheduleOfflineConfirmation() {
    if (disposed || lastValue == true || offlineConfirmationTimer != null) {
      return;
    }

    offlineConfirmationCancelled = false;
    offlineConfirmationTimer = Timer(_offlineConfirmationDelay, () {
      offlineConfirmationTimer = null;
      unawaited(confirmOffline());
    });
  }

  confirmOffline = () async {
    if (offlineConfirmationRunning) {
      offlineConfirmationPending = true;
      return;
    }

    offlineConfirmationRunning = true;
    offlineConfirmationPending = false;
    try {
      final isOffline = await _readOfflineStatus(connectivity);
      if (!disposed && !offlineConfirmationCancelled) {
        offlineConfirmationCancelled = true;
        emit(isOffline ?? true);
      }
    } finally {
      offlineConfirmationRunning = false;
      if (offlineConfirmationPending) {
        offlineConfirmationPending = false;
        scheduleOfflineConfirmation();
      }
    }
  };

  void emitStatus(bool value) {
    if (!value) {
      cancelOfflineConfirmation();
      emit(value);
      return;
    }

    if (offlineConfirmationRunning) {
      if (offlineConfirmationCancelled) offlineConfirmationPending = true;
      return;
    }
    scheduleOfflineConfirmation();
  }

  Future<void> refresh() async {
    final existingCheck = activeCheck;
    if (existingCheck != null) {
      if (activeCheckInvalidated) refreshPending = true;
      await existingCheck;
      return;
    }

    activeCheckInvalidated = false;
    final check = () async {
      final isOffline = await _readOfflineStatus(connectivity);
      if (disposed || activeCheckInvalidated) return;
      if (isOffline != null) {
        emitStatus(isOffline);
      } else if (lastValue == null) {
        emitStatus(false);
      }
    }();
    activeCheck = check;
    try {
      await check;
    } finally {
      activeCheck = null;
      if (refreshPending && !disposed) {
        refreshPending = false;
        unawaited(refresh());
      }
    }
  }

  final subscription = connectivity.onConnectivityChanged.listen(
    (result) {
      final isOffline = isOfflineConnectivity(result);
      // Duplicate events can contain cached state while a resume check is
      // running. Only a real state transition should supersede that check.
      if (isOffline != lastValue && activeCheck != null) {
        activeCheckInvalidated = true;
      }
      emitStatus(isOffline);
    },
    onError: (Object error, StackTrace stackTrace) {
      if (disposed) return;
      logger.d(
        'Failed to observe connectivity changes',
        error: error,
        stackTrace: stackTrace,
      );
      controller.addError(error, stackTrace);
    },
  );
  final lifecycleListener = AppLifecycleListener(
    onResume: () => unawaited(refresh()),
  );

  ref.onDispose(() {
    disposed = true;
    cancelOfflineConfirmation();
    lifecycleListener.dispose();
    unawaited(subscription.cancel());
    unawaited(controller.close());
  });

  unawaited(refresh());
  return controller.stream;
}
