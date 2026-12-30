import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Emits low-volume breadcrumbs for user-initiated session controls.
abstract final class SessionControlBreadcrumbs {
  static const _cooldown = Duration(seconds: 10);
  static final Map<String, Timer> _cooldowns = {};
  static bool _sessionActive = false;

  @visibleForTesting
  static void Function(Breadcrumb breadcrumb)? breadcrumbSink;

  @visibleForTesting
  static void reset() {
    endSession();
    breadcrumbSink = null;
  }

  static void beginSession() {
    _cancelCooldowns();
    _sessionActive = true;
  }

  static void endSession() {
    _sessionActive = false;
    _cancelCooldowns();
  }

  static void _cancelCooldowns() {
    for (final timer in _cooldowns.values) {
      timer.cancel();
    }
    _cooldowns.clear();
  }

  static void callbackStarted(String control, {String? source}) {
    _record(control, 'callback_started', _sourceData(source));
  }

  static void callbackCompleted(String control, {String? source}) {
    _record(control, 'callback_completed', _sourceData(source));
  }

  static void callbackFailed(String control, Object error, {String? source}) {
    _record(control, 'callback_failed', {
      ..._sourceData(source),
      'error_type': error.runtimeType.toString(),
    });
  }

  static void callbackFailedWithReason(String control, String reason) {
    _record(control, 'callback_failed', {'failure_reason': reason});
  }

  static Map<String, Object> _sourceData(String? source) =>
      source == null ? const {} : {'source': source};

  static void pointer(String control, {required bool enabled}) {
    _record(control, 'pointer', {'enabled': enabled});
  }

  static FutureOr<T> run<T>(
    String control,
    FutureOr<T> Function() callback, {
    String? source,
  }) {
    callbackStarted(control, source: source);
    try {
      final result = callback();
      if (result is Future<T>) {
        return result.then<T>(
          (value) {
            callbackCompleted(control, source: source);
            return value;
          },
          onError: (Object error, StackTrace stackTrace) {
            callbackFailed(control, error, source: source);
            Error.throwWithStackTrace(error, stackTrace);
          },
        );
      }
      callbackCompleted(control, source: source);
      return result;
    } catch (error, stackTrace) {
      callbackFailed(control, error, source: source);
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  static void _record(String control, String event, Map<String, Object> data) {
    final key = '$control:$event:${data['enabled'] ?? ''}';
    if (_sessionActive) {
      if (_cooldowns.containsKey(key)) return;
      _cooldowns[key] = Timer(_cooldown, () => _cooldowns.remove(key));
    }
    final breadcrumb = Breadcrumb(
      message: 'Session control $event',
      category: 'session.controls.ui',
      data: {'control': control, ...data},
    );
    final sink = breadcrumbSink;
    if (sink != null) {
      sink(breadcrumb);
    } else {
      unawaited(Sentry.addBreadcrumb(breadcrumb));
    }
  }
}
