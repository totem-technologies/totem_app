import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart'
    as mobile_api
    show RoomStatus;
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/options/session_actions.dart';
import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';

enum SessionExitAction { leave, end }

class LeaveSessionConfirmationDialog extends ConsumerWidget {
  const LeaveSessionConfirmationDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isKeeper = ref.watch(isCurrentUserKeeperProvider);
    final isEnded = ref.watch(
      currentSessionStateProvider.select(
        (s) => s?.roomState.status == mobile_api.RoomStatus.ended,
      ),
    );
    return ConfirmationDialog(
      title: isKeeper && !isEnded ? 'End session?' : 'Are you sure?',
      content: isKeeper && !isEnded
          ? 'Would you like to end the session for everyone or leave without ending it?'
          : 'Are you sure you want to leave the session?',
      confirmButtonText: isKeeper && !isEnded
          ? 'End session for everyone'
          : 'Leave session',
      // Ending owns its backend deadline; a dialog timeout would race it.
      actionTimeout: null,
      onConfirm: () async {
        if (isKeeper && !isEnded) {
          final currentSession = ref.read(currentSessionProvider);
          if (currentSession == null) return;
          final ended = await endSessionWithErrorHandling(
            context,
            currentSession,
          );
          if (!ended) return;
          TotemRouter.instance.setTabCloseConfirmationEnabled(false);
          if (context.mounted) {
            Navigator.of(context).pop(SessionExitAction.end);
          }
          return;
        }
        TotemRouter.instance.setTabCloseConfirmationEnabled(false);
        Navigator.of(context).pop(SessionExitAction.leave);
      },
      extraButtons: [
        if (isKeeper && !isEnded)
          ConfirmationDialogButton.outlined(
            onConfirm: () async {
              TotemRouter.instance.setTabCloseConfirmationEnabled(false);
              Navigator.of(context).pop(SessionExitAction.leave);
            },
            type: ConfirmationDialogType.destructive,
            child: const Text('Leave without ending'),
          ),
      ],
    );
  }
}
