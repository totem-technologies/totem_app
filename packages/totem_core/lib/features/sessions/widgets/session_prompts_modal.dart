import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_prompts_controller.dart';
import 'package:totem_core/features/sessions/presentation/session_action_feedback.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/responsive_modal.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';

const _maxPromptLength = 1000;

/// From this tile width up, a prompt's actions share its row; narrower, they
/// stack under the prompt text.
const double _inlinePromptActionsMinWidth = 480;

Future<void> showSessionPromptsModal(
  BuildContext context, {
  required String sessionSlug,
}) {
  final container = ProviderScope.containerOf(context, listen: false);
  if (!container.read(isCurrentUserKeeperProvider)) return Future.value();

  if (container.read(currentSessionProvider) != null) {
    container
        .read(sessionPresentationProvider.notifier)
        .openPanel(SessionPanel.prompts);
    return Future.value();
  }
  return presentSessionPrompts(context, sessionSlug: sessionSlug);
}

const sessionPromptsRouteName = 'session-prompts';
Future<void> presentSessionPrompts(
  BuildContext context, {
  required String sessionSlug,
  bool useDrawer = false,
}) {
  if (useDrawer) {
    return showSessionPanelOverlay(
      context,
      routeName: sessionPromptsRouteName,
      builder: (sheet) =>
          SessionPromptsModal(sessionSlug: sessionSlug, sheet: sheet),
    );
  }
  return showResponsiveModal<void>(
    context: sessionNavigatorContext(context),
    useRootNavigator: false,
    routeSettings: const RouteSettings(name: sessionPromptsRouteName),
    showDragHandle: false,
    bottomSheetBackgroundColor: AppTheme.cream,
    dialogBackgroundColor: AppTheme.cream,
    dialogClipBehavior: Clip.antiAlias,
    bottomSheetBuilder: (_) =>
        SessionPromptsModal(sessionSlug: sessionSlug, sheet: true),
    largeScreenBuilder: (_) => SizedBox(
      width: 600,
      child: SessionPromptsModal(sessionSlug: sessionSlug),
    ),
  );
}

class SessionPromptsModal extends ConsumerStatefulWidget {
  const SessionPromptsModal({
    required this.sessionSlug,
    this.sheet = false,
    super.key,
  });

  final String sessionSlug;

  /// Whether the panel is presented as a phone bottom sheet.
  final bool sheet;

  @override
  ConsumerState<SessionPromptsModal> createState() =>
      _SessionPromptsModalState();
}

class _SessionPromptsModalState extends ConsumerState<SessionPromptsModal> {
  final Map<int, GlobalKey> _promptKeys = {};
  bool _editing = false;
  bool _settingPrompt = false;

  Future<void> _addOrEdit([int? promptId]) async {
    final prompts = ref.read(
      sessionPromptsControllerProvider(widget.sessionSlug),
    );
    final prompt = promptId == null
        ? null
        : prompts.prompts.where((prompt) => prompt.id == promptId).firstOrNull;
    if (promptId != null && prompt == null) return;
    final controller = ref.read(
      sessionPromptsControllerProvider(widget.sessionSlug).notifier,
    );
    _editing = true;
    try {
      await _promptText(
        context,
        initialText: prompt?.prompt,
        onSave: (text) => prompt == null
            ? controller.addPrompt(text)
            : controller.editPrompt(prompt.id, text),
        errorMessage: () => mounted
            ? ref
                  .read(sessionPromptsControllerProvider(widget.sessionSlug))
                  .message
            : null,
      );
    } finally {
      _editing = false;
    }
  }

  Future<void> _deletePrompt(int id) async {
    if (await _confirmPromptDeletion(context) != true || !mounted) return;
    await ref
        .read(sessionPromptsControllerProvider(widget.sessionSlug).notifier)
        .deletePrompt(id);
  }

  GlobalKey _promptKey(int id) => _promptKeys.putIfAbsent(id, GlobalKey.new);

  Future<bool> _setCurrentPrompt({
    String? customPrompt,
    int? sessionPromptId,
    bool reportFailure = true,
  }) async {
    if (!mounted) return false;
    final session = ref.read(currentSessionProvider);
    final prompts = ref.read(
      sessionPromptsControllerProvider(widget.sessionSlug),
    );
    if (session == null || prompts.mutating || _settingPrompt) return false;
    final feedback = ref.read(sessionActionFeedbackProvider.notifier);
    setState(() => _settingPrompt = true);
    try {
      await ref
          .read(sessionKeeperControllerProvider(session).notifier)
          .setPrompt(
            customPrompt: customPrompt,
            sessionPromptId: sessionPromptId,
          );
      return true;
    } catch (error, stackTrace) {
      if (reportFailure) {
        feedback.report(SessionAction.setPrompt, error, stackTrace: stackTrace);
      }
      return false;
    } finally {
      if (mounted) setState(() => _settingPrompt = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final prompts = ref.watch(
      sessionPromptsControllerProvider(widget.sessionSlug),
    );
    final localPrompts = prompts.prompts;
    final saving = prompts.mutating || _settingPrompt;

    ref.listen<SessionPromptsState>(
      sessionPromptsControllerProvider(widget.sessionSlug),
      (previous, next) {
        if (!_editing &&
            next.snapshot != null &&
            next.message != null &&
            next.message != previous?.message) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(next.message!)));
        }
      },
    );

    final roomState = ref.watch(
      currentSessionStateProvider.select((state) => state?.roomState),
    );
    final currentRound = roomState?.roundNumber;
    ref.listen<int?>(
      currentSessionStateProvider.select(
        (state) => state?.roomState.roundPromptId.value,
      ),
      (previous, next) {
        if (previous != next) {
          ref
              .read(
                sessionPromptsControllerProvider(widget.sessionSlug).notifier,
              )
              .refresh();
        }
      },
    );
    final currentRoundPrompt = ref.watch(currentSessionPromptProvider);
    final currentPromptId = roomState?.roundPromptId.value;
    final hasCurrentPreparedPrompt = currentPromptId != null;
    final showCustomCurrentPrompt =
        currentRoundPrompt != null && !hasCurrentPreparedPrompt;
    final theme = Theme.of(context);
    const horizontalPadding = sessionPanelHorizontalPadding;
    // The first load already shows the body's loading indicator.
    final busyLabel = saving
        ? 'Saving prompts'
        : prompts.loading && prompts.snapshot != null
        ? 'Refreshing prompts'
        : null;

    return PopScope(
      canPop: !saving,
      child: SessionPanelScaffold(
        title: 'Session Prompts',
        subtitle: 'Drag to reorder prompts.',
        closeLabel: 'Close session prompts',
        onClose: saving
            ? null
            : () => closeSessionPanel(context, ref, SessionPanel.prompts),
        sheet: widget.sheet,
        headerTrailing: busyLabel == null
            ? null
            : SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator.adaptive(
                  strokeWidth: 2,
                  semanticsLabel: busyLabel,
                ),
              ),
        body: CustomScrollView(
          shrinkWrap: widget.sheet,
          slivers: [
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
            if (showCustomCurrentPrompt)
              SliverPadding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: horizontalPadding,
                ),
                sliver: SliverToBoxAdapter(
                  child: _PromptTile(
                    key: ValueKey('custom-current-$currentRound'),
                    prompt: SessionPromptSchema(
                      id: 0,
                      prompt: currentRoundPrompt,
                      position: 0,
                      consumedRoundNumbers: currentRound == null
                          ? const []
                          : [currentRound],
                    ),
                    current: true,
                    onEdit: () => _promptText(
                      context,
                      initialText: currentRoundPrompt,
                      onSave: (text) => _setCurrentPrompt(
                        customPrompt: text,
                        reportFailure: false,
                      ),
                    ),
                  ),
                ),
              ),
            if (prompts.snapshot == null)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: prompts.loading
                      ? const LoadingIndicator(
                          semanticsLabel: 'Loading prompts',
                        )
                      : Theme(
                          data: theme.copyWith(
                            textTheme: theme.textTheme.apply(
                              bodyColor: AppTheme.slate,
                              displayColor: AppTheme.slate,
                            ),
                          ),
                          child: DefaultTextStyle.merge(
                            style: const TextStyle(color: AppTheme.slate),
                            child: ErrorScreen(
                              hideAppBar: true,
                              showHomeButton: false,
                              title: 'Failed to load the prompts',
                              onRetry: () => ref
                                  .read(
                                    sessionPromptsControllerProvider(
                                      widget.sessionSlug,
                                    ).notifier,
                                  )
                                  .refresh(),
                            ),
                          ),
                        ),
                ),
              )
            else if (localPrompts.isNotEmpty)
              SliverPadding(
                padding: const EdgeInsetsDirectional.symmetric(
                  horizontal: horizontalPadding,
                ),
                sliver: SliverReorderableList(
                  itemCount: localPrompts.length,
                  onReorderItem: saving
                      ? (_, _) {}
                      : (oldIndex, newIndex) => ref
                            .read(
                              sessionPromptsControllerProvider(
                                widget.sessionSlug,
                              ).notifier,
                            )
                            .reorderPrompt(localPrompts[oldIndex].id, newIndex),
                  itemBuilder: (context, index) {
                    final prompt = localPrompts[index];
                    final current = prompt.id == currentPromptId;
                    return _PromptTile(
                      key: _promptKey(prompt.id),
                      prompt: prompt,
                      current: current,
                      index: index,
                      saving: saving,
                      onEdit: () => _addOrEdit(prompt.id),
                      onSelect: currentRound == null || current
                          ? null
                          : () => _setCurrentPrompt(sessionPromptId: prompt.id),
                      onDelete: () => _deletePrompt(prompt.id),
                    );
                  },
                ),
              ),
          ],
        ),
        footer: SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: saving || prompts.snapshot == null ? null : _addOrEdit,
            style: SessionButtonStyle.filled(),
            child: const Text('Add Prompt'),
          ),
        ),
      ),
    );
  }
}

class _PromptTile extends StatelessWidget {
  const _PromptTile({
    required this.prompt,
    super.key,
    this.current = false,
    this.index,
    this.saving = false,
    this.onEdit,
    this.onDelete,
    this.onSelect,
  });

  final SessionPromptSchema prompt;
  final bool current;
  final int? index;
  final bool saving;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const foreground = AppTheme.slate;
    final dragHandle = SizedBox(
      width: 40,
      height: 40,
      child: Center(
        child: index == null
            ? const TotemIcon(TotemIcons.history, size: 18, color: foreground)
            : Tooltip(
                message: 'Drag to reorder prompts',
                child: ReorderableDragStartListener(
                  index: index!,
                  enabled: !saving,
                  child: const SizedBox.square(
                    dimension: 40,
                    child: Center(
                      child: TotemIcon(
                        TotemIcons.reorder,
                        size: 18,
                        color: foreground,
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
    final promptText = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (current)
            Text(
              'Current prompt',
              style: theme.textTheme.labelSmall?.copyWith(
                // Mauve on the tinted current-card wash fails AA.
                color: AppTheme.messagePurpleText,
                fontWeight: FontWeight.bold,
              ),
            ),
          SelectableText(
            prompt.prompt,
            style: theme.textTheme.bodyLarge?.copyWith(color: foreground),
          ),
          if (!current && prompt.consumedRoundNumbers.isNotEmpty)
            Text(
              'Used in round${prompt.consumedRoundNumbers.length == 1 ? '' : 's'} ${prompt.consumedRoundNumbers.length < 3 ? prompt.consumedRoundNumbers.join(' and ') : '${prompt.consumedRoundNumbers.take(prompt.consumedRoundNumbers.length - 1).join(', ')}, and ${prompt.consumedRoundNumbers.last}'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppTheme.messagePurpleText,
              ),
            ),
        ],
      ),
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        if (onSelect != null)
          if (prompt.consumedRoundNumbers.isNotEmpty)
            OutlinedButton(
              onPressed: saving ? null : onSelect,
              style: SessionButtonStyle.outlined(compact: true),
              child: const Text('Use now'),
            )
          else
            ElevatedButton(
              onPressed: saving ? null : onSelect,
              style: SessionButtonStyle.filled(compact: true),
              child: const Text('Use now'),
            ),
        if (onEdit != null)
          IconButton(
            tooltip: current ? 'Edit current prompt' : 'Edit prompt',
            onPressed: saving ? null : onEdit,
            icon: const TotemIcon(TotemIcons.edit, size: 18, color: foreground),
          ),
        if (onDelete != null)
          IconButton(
            tooltip: 'Delete prompt',
            onPressed: saving ? null : onDelete,
            icon: const TotemIcon(
              TotemIcons.delete,
              size: 18,
              color: foreground,
            ),
          ),
      ],
    );
    return Container(
      margin: const EdgeInsetsDirectional.only(bottom: 8),
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: 10,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: current
            ? AppTheme.messagePurpleLight
            : prompt.consumedRoundNumbers.isNotEmpty
            // Used prompts read as faded cards.
            ? AppTheme.white.withValues(alpha: 0.6)
            : AppTheme.white,
        borderRadius: BorderRadius.circular(16),
        border: current
            ? Border.all(color: AppTheme.mauve)
            : prompt.consumedRoundNumbers.isNotEmpty
            ? Border.all(color: AppTheme.mauve.withValues(alpha: 0.3))
            : null,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth < _inlinePromptActionsMinWidth
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [dragHandle, promptText]),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: actions,
                  ),
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [dragHandle, promptText, actions],
              ),
      ),
    );
  }
}

Future<bool?> _confirmPromptDeletion(BuildContext context) {
  return showDialog<bool>(
    context: sessionNavigatorContext(context),
    useRootNavigator: false,
    builder: (context) => ConfirmationDialog(
      title: 'Delete Prompt?',
      content: 'Are you sure you want to delete this prompt?',
      confirmButtonText: 'Delete',
      type: ConfirmationDialogType.destructive,
      onConfirm: () async => Navigator.of(context).pop(true),
    ),
  );
}

Future<void> _promptText(
  BuildContext context, {
  required Future<bool> Function(String) onSave,
  String? initialText,
  String? Function()? errorMessage,
}) => showDialog<void>(
  context: sessionNavigatorContext(context),
  useRootNavigator: false,
  builder: (_) => _PromptEditorDialog(
    initialText: initialText,
    onSave: onSave,
    errorMessage: errorMessage,
  ),
);

class _PromptEditorDialog extends StatefulWidget {
  const _PromptEditorDialog({
    required this.onSave,
    this.initialText,
    this.errorMessage,
  });
  final String? initialText;
  final Future<bool> Function(String) onSave;
  final String? Function()? errorMessage;
  @override
  State<_PromptEditorDialog> createState() => _PromptEditorDialogState();
}

class _PromptEditorDialogState extends State<_PromptEditorDialog> {
  late final controller = TextEditingController(text: widget.initialText);
  final focusNode = FocusNode();
  final formKey = GlobalKey<FormState>();
  String? error;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && focusNode.canRequestFocus) focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    focusNode.dispose();
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ConfirmationDialog(
      title: widget.initialText == null ? 'Add prompt' : 'Edit prompt',
      content: 'Enter a discussion prompt for this Session.',
      confirmButtonText: 'Save',
      type: ConfirmationDialogType.standard,
      actionTimeout: null,
      contentWidget: Form(
        key: formKey,
        child: TextFormField(
          controller: controller,
          focusNode: focusNode,
          maxLength: _maxPromptLength,
          minLines: 3,
          maxLines: 5,
          style: const TextStyle(color: AppTheme.slate),
          cursorColor: AppTheme.mauve,
          decoration: InputDecoration(
            errorText: error,
            hintText: 'Discussion prompt',
            hintStyle: const TextStyle(color: AppTheme.gray),
            filled: true,
            fillColor: Colors.white,
            counterStyle: const TextStyle(color: AppTheme.gray),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.gray),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.mauve),
            ),
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.errorColor),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.errorColor),
            ),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Enter a prompt';
            }
            if (value.trim().length > _maxPromptLength) {
              return 'Prompts can be at most $_maxPromptLength characters';
            }
            return null;
          },
        ),
      ),
      onConfirm: () async {
        if (!formKey.currentState!.validate()) return;
        final saved = await widget.onSave(controller.text.trim());
        if (!context.mounted) return;
        if (saved) {
          Navigator.of(context).pop();
        } else {
          setState(
            () => error =
                widget.errorMessage?.call() ??
                'Could not save the prompt. Please try again.',
          );
        }
      },
    );
  }
}
