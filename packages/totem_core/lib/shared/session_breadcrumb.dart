import 'package:sentry_flutter/sentry_flutter.dart';

/// Adds a best-effort breadcrumb to the current Sentry session.
///
/// Telemetry failures are intentionally ignored so diagnostics never interrupt
/// the operation that recorded the breadcrumb.
void addSessionBreadcrumb(
  String category,
  String message, {
  Map<String, Object?> data = const {},
  Future<void> Function(Breadcrumb breadcrumb)? addBreadcrumb,
}) {
  try {
    (addBreadcrumb ?? Sentry.addBreadcrumb)(
      Breadcrumb(message: message, category: category, data: data),
    ).catchError((Object _) {});
  } catch (_) {
    // Breadcrumbs must not affect application behavior.
  }
}
