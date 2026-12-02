import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/admission/keeper_admission_panel.dart';
import 'package:totem_core/features/sessions/admission/session_admission_scope.dart';
import 'package:totem_core/features/sessions/admission/session_admission_service.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/notifications.dart';
import 'package:totem_core/shared/widgets/responsive_modal.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

class SessionAdmissionOverlay extends ConsumerStatefulWidget {
  const SessionAdmissionOverlay({
    required this.sessionSlug,
    required this.child,
    super.key,
  });

  final String sessionSlug;
  final Widget child;

  @override
  ConsumerState<SessionAdmissionOverlay> createState() =>
      _SessionAdmissionOverlayState();
}

class _SessionAdmissionOverlayState
    extends ConsumerState<SessionAdmissionOverlay> {
  final _notifications = NotificationController();
  Object? _lastError;
  SessionAdmissionService? _service;

  @override
  void dispose() {
    _service?.removeListener(_changed);
    _notifications.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = ref.watch(currentSessionProvider)?.admission;
    if (!identical(service, _service)) {
      _service?.removeListener(_changed);
      _service = service;
      service?.addListener(_changed);
    }
    return SessionAdmissionScope(
      onRetry: service?.sync,
      requests: service?.requests ?? const [],
      permanentlyDeclined: service?.snapshot?.permanentlyDeclined ?? const [],
      enabled: service?.approvalRequired ?? true,
      busy: service?.busy ?? false,
      loading: service?.loading ?? false,
      error: service?.error,
      onDecision: (entry, approve) async {
        if (service != null) await service.decide(entry, approve);
      },
      onDeclinePermanently: (entry) async {
        if (service != null) await service.declinePermanently(entry);
      },
      onAllow: (entry) async {
        if (service != null) await service.allow(entry);
      },
      onAdmitAll: () => service?.admitAll() ?? Future.value(false),
      child: widget.child,
    );
  }

  void _changed() {
    if (!mounted) return;
    final service = ref.read(currentSessionProvider)?.admission;
    final error = service?.error;
    if (error != null && error != _lastError) {
      _notifications.showError(
        context,
        icon: TotemIcons.errorOutlined,
        title: 'Admission could not be updated',
        message: 'Please check your connection and try again.',
      );
    }
    _lastError = error;
    setState(() {});
  }
}

const sessionAdmissionRouteName = 'session-admission';

class SessionAdmissionQueueControl extends ConsumerWidget {
  const SessionAdmissionQueueControl({this.child, super.key});

  final Widget? child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admission = SessionAdmissionScope.maybeOf(context);
    if (admission == null || !admission.enabled && admission.requests.isEmpty) {
      return child ?? const SizedBox.shrink();
    }
    final button = OutlinedButton.icon(
      onPressed: () => unawaited(_showSessionAdmission(context, ref)),
      style: SessionButtonStyle.outlined(compact: true),
      icon: const Icon(Icons.people_outline),
      label: Text('Waiting to join (${admission.requests.length})'),
    );
    return child == null
        ? button
        : Column(mainAxisSize: MainAxisSize.min, children: [button, child!]);
  }
}

Future<void> _showSessionAdmission(BuildContext context, WidgetRef ref) async {
  ref
      .read(sessionPresentationProvider.notifier)
      .togglePanel(SessionPanel.admission);
}

Future<void> presentSessionAdmission(BuildContext context) async {
  final kind = ViewportResolver.getViewportKind(context);
  if (kind == ViewportKind.mediumSmall || kind == ViewportKind.mediumPlus) {
    await showSessionSidePanelDrawer(
      context,
      settings: const RouteSettings(name: sessionAdmissionRouteName),
      child: const SessionAdmissionPanel(),
    );
    return;
  }
  await showResponsiveModal<void>(
    context: context,
    routeSettings: const RouteSettings(name: sessionAdmissionRouteName),
    showDragHandle: true,
    bottomSheetBackgroundColor: AppTheme.cream,
    dialogBackgroundColor: AppTheme.cream,
    bottomSheetBuilder: (_) =>
        const SizedBox(height: 420, child: SessionAdmissionPanel()),
    largeScreenBuilder: (_) => const SizedBox(
      width: sessionSidePanelWidth,
      child: SessionAdmissionPanel(docked: true),
    ),
  );
}

class SessionAdmissionPanel extends ConsumerWidget {
  const SessionAdmissionPanel({this.docked = false, super.key});

  final bool docked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final admission = SessionAdmissionScope.maybeOf(context);
    if (admission == null) return const SizedBox.shrink();
    void close() => ref
        .read(sessionPresentationProvider.notifier)
        .closePanel(expectedPanel: SessionPanel.admission);
    return Material(
      color: AppTheme.cream,
      child: SafeArea(
        child: KeeperAdmissionPanel(
          requests: admission.requests,
          busy: admission.busy,
          loading: admission.loading,
          error: admission.error,
          onRetry: admission.onRetry,
          embedded: true,
          desktop: docked,
          onDecision: admission.onDecision,
          onDeclinePermanently: admission.onDeclinePermanently,

          onAdmitAll: () async {
            await admission.onAdmitAll();
          },
          onClose: close,
        ),
      ),
    );
  }
}
