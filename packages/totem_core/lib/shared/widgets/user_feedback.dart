import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/core/repositories/user_repository.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/responsive_modal.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';

typedef OnFeedbackSubmitted = AsyncValueSetter<String>;

Future<void> showUserFeedbackPopup(
  BuildContext context, {
  OnFeedbackSubmitted? onFeedbackSubmitted,
}) {
  return showResponsiveModal<void>(
    context: context,
    showDragHandle: false,
    useRootNavigator: true,
    isScrollControlled: true,
    bottomSheetBuilder: (context) =>
        UserFeedback(onFeedbackSubmitted: onFeedbackSubmitted),
    largeScreenBuilder: (context) => SizedBox(
      width: 400,
      child: UserFeedback(onFeedbackSubmitted: onFeedbackSubmitted),
    ),
  );
}

class UserFeedback extends ConsumerStatefulWidget {
  const UserFeedback({required this.onFeedbackSubmitted, super.key});

  final OnFeedbackSubmitted? onFeedbackSubmitted;

  @override
  ConsumerState<UserFeedback> createState() => _UserFeedbackState();
}

class _UserFeedbackState extends ConsumerState<UserFeedback> {
  var _loading = false;
  final _feedbackController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _onSubmitFeedback() async {
    if (!_formKey.currentState!.validate()) return;

    final message = _feedbackController.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    setState(() => _loading = true);

    try {
      if (widget.onFeedbackSubmitted != null) {
        await widget.onFeedbackSubmitted!(message);
      } else {
        await _submit(message);
      }

      navigator.pop();
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Thank you for your feedback!\nWe appreciate your input.',
          ),
          duration: Duration(seconds: 3),
        ),
      );
    } catch (error, stackTrace) {
      if (mounted) {
        ErrorHandler.handleApiError(
          context,
          error,
          stackTrace: stackTrace,
          onRetry: _onSubmitFeedback,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit(String message) async {
    final success = await ref
        .read(userFeedbackRepositoryProvider.notifier)
        .submitFeedback(message);
    if (!success) {
      throw Exception('Failed to submit feedback. Please try again.');
    }
  }

  Map<ShortcutActivator, Intent> get _submitShortcutActivators {
    return switch (Theme.of(context).platform) {
      TargetPlatform.macOS => const {
        SingleActivator(LogicalKeyboardKey.enter, meta: true): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter, meta: true):
            ActivateIntent(),
      },
      TargetPlatform.windows || TargetPlatform.linux => const {
        SingleActivator(LogicalKeyboardKey.enter, control: true):
            ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.numpadEnter, control: true):
            ActivateIntent(),
      },
      TargetPlatform.android ||
      TargetPlatform.iOS ||
      TargetPlatform.fuchsia => const {},
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keyboardHeight = MediaQuery.viewInsetsOf(context).bottom;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (_feedbackController.text.isNotEmpty) {
          return await showDialog(
            context: context,
            builder: (context) {
              return ConfirmationDialog(
                title: 'Discard Feedback?',
                content:
                    'You have unsent feedback. Are you sure you want to discard it?',
                confirmButtonText: 'Discard',
                onConfirm: () async {
                  _feedbackController.clear();
                  if (mounted) {
                    Navigator.of(context).pop(); // close the dialog
                    Navigator.of(context).pop(); // close the feedback sheet
                  }
                },
              );
            },
          );
        }
        Navigator.of(context).pop();
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: EdgeInsetsDirectional.only(
          start: 24,
          end: 24,
          bottom: 24 + keyboardHeight,
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SheetDragHandle(),
                  Text(
                    'Feedback',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),

                  Text(
                    'We love hearing about how we can improve Totem. Leave any feedback you have here.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 32),

                  Shortcuts(
                    shortcuts: _submitShortcutActivators,
                    child: Actions(
                      actions: {
                        ActivateIntent: CallbackAction<ActivateIntent>(
                          onInvoke: (_) {
                            if (!_loading) {
                              _onSubmitFeedback();
                            }
                            return null;
                          },
                        ),
                      },
                      child: TextFormField(
                        controller: _feedbackController,
                        maxLines: 6,
                        minLines: 4,
                        enabled: !_loading,
                        decoration: const InputDecoration(
                          hintText:
                              'Share your thoughts, suggestions, or report issues...',
                        ),
                        style: TextStyle(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Please enter your feedback';
                          }
                          if (value.trim().length < 8) {
                            return 'Please provide more detailed feedback (at least 8 characters)';
                          }
                          return null;
                        },
                        textInputAction: TextInputAction.newline,
                        textCapitalization: TextCapitalization.sentences,
                        onFieldSubmitted: (_) =>
                            _loading ? null : _onSubmitFeedback(),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _loading ? null : _onSubmitFeedback,
                      child: _loading
                          ? const LoadingIndicator()
                          : const Text('Submit Feedback'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
