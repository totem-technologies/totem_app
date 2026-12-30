import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:totem_core/shared/session_breadcrumb.dart';

String _runOperationWithFailingBreadcrumb(
  Future<void> Function(Breadcrumb) addBreadcrumb,
) {
  addSessionBreadcrumb('test', 'failure', addBreadcrumb: addBreadcrumb);
  return 'operation completed';
}

void main() {
  test('application work continues after a synchronous telemetry failure', () {
    final result = _runOperationWithFailingBreadcrumb(
      (_) => throw StateError('telemetry unavailable'),
    );

    check(result).equals('operation completed');
  });

  test(
    'application work continues and async telemetry errors are handled',
    () async {
      final telemetry = Completer<void>();
      final result = _runOperationWithFailingBreadcrumb(
        (_) => telemetry.future,
      );

      telemetry.completeError(StateError('telemetry unavailable'));
      await Future<void>.value();

      check(result).equals('operation completed');
    },
  );
}
