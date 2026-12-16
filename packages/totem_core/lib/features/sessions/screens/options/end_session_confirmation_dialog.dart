import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';

import 'package:totem_core/features/sessions/screens/options/session_actions.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';

class EndSessionConfirmationDialog extends ConsumerWidget {
  const EndSessionConfirmationDialog({required this.session, super.key});

  final SessionController session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ConfirmationDialog(
      title: 'End session',
      content: 'Are you sure you want to end the session?',
      confirmButtonText: 'End session',
      // Ending owns its backend deadline; a dialog timeout would race it.
      actionTimeout: null,
      onConfirm: () async {
        final ended = await endSessionWithErrorHandling(ref, session);
        if (ended && context.mounted) Navigator.of(context).pop();
      },
    );
  }
}
