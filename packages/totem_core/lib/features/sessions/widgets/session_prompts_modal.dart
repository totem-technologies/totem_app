import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_prompts_controller.dart';
import 'package:totem_core/features/sessions/presentation/session_action_feedback.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/session_navigator_scope.dart';
import 'package:totem_core/features/sessions/widgets/session_side_panel.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/confirmation_dialog.dart';
import 'package:totem_core/shared/widgets/error_screen.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';
import 'package:totem_core/shared/widgets/responsive_modal.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';
import 'package:totem_core/shared/widgets/sheet_drag_handle.dart';
import 'package:totem_core/shared/widgets/viewport_resolver.dart';

const _maxPromptLength = 1000;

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
  final kind = ViewportResolver.getViewportKind(context);
  if (useDrawer &&
      (kind == ViewportKind.mediumSmall || kind == ViewportKind.mediumPlus)) {
    return showSessionSidePanelDrawer(
      sessionNavigatorContext(context),
      settings: const RouteSettings(name: sessionPromptsRouteName),
      child: SessionPromptsModal(sessionSlug: sessionSlug),
    );
  }
  return showResponsiveModal<void>(
    context: sessionNavigatorContext(context),
    useRootNavigator: false,
    routeSettings: const RouteSettings(name: sessionPromptsRouteName),
    showDragHandle: false,
    bottomSheetBackgroundColor: AppTheme.cream,
    dialogBackgroundColor: AppTheme.cream,
    bottomSheetBuilder: (_) => SessionPromptsModal(sessionSlug: sessionSlug),
    largeScreenBuilder: (_) => SizedBox(
      width: 600,
      child: SessionPromptsModal(sessionSlug: sessionSlug),
    ),
  );
}

class SessionPromptsModal extends ConsumerStatefulWidget {
  const SessionPromptsModal({
    required this.sessionSlug,
    this.embedded = false,
    super.key,
  });

  final String sessionSlug;
  final bool embedded;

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

  void _closePanel() {
    if (widget.embedded || ref.read(currentSessionProvider) != null) {
      ref
          .read(sessionPresentationProvider.notifier)
          .closePanel(expectedPanel: SessionPanel.prompts);
      return;
    }
    Navigator.of(context).maybePop();
  }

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
    final horizontalPadding = widget.embedded ? 16.0 : 20.0;

    return PopScope(
      canPop: !saving,
      child: Material(
        // The docked panel sits on the room background, so it paints its
        // own surface; sheets and dialogs already get one from the route.
        type: widget.embedded ? MaterialType.canvas : MaterialType.transparency,
        color: widget.embedded ? AppTheme.sessionPanelSurface : null,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.max,
            children: [
              if (!widget.embedded) const SheetDragHandle(),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  horizontalPadding,
                  widget.embedded ? 12 : 0,
                  horizontalPadding,
                  12,
                ),
                child: Row(
                  children: [
                    SizedBox.square(
                      dimension: 40,
                      child: Center(
                        child: saving || prompts.loading
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator.adaptive(
                                  strokeWidth: 2,
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'Session Prompts',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Drag to reorder prompts.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: Colors.black,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      height: 40,
                      child: IconButton(
                        tooltip: 'Close',
                        padding: EdgeInsetsDirectional.zero,
                        onPressed: saving ? null : _closePanel,
                        icon: const TotemIcon(
                          TotemIcons.x,
                          size: 16,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: CustomScrollView(
                  slivers: [
                    if (showCustomCurrentPrompt)
                      SliverPadding(
                        padding: EdgeInsetsDirectional.symmetric(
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
                            panelLayout: widget.embedded,
                            saving: saving,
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
                              // RoomBackground forces white body text during a
                              // live session; keep the error title readable on
                              // the cream / tinted panel surface.
                              : Theme(
                                  data: theme.copyWith(
                                    textTheme: theme.textTheme.apply(
                                      bodyColor: Colors.black,
                                      displayColor: Colors.black,
                                    ),
                                  ),
                                  child: DefaultTextStyle.merge(
                                    style: const TextStyle(color: Colors.black),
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
                        padding: EdgeInsetsDirectional.symmetric(
                          horizontal: horizontalPadding,
                        ),
                        sliver: SliverReorderableList(
                          itemCount: localPrompts.length,
                          onReorderItem: saving
                              ? (_, _) {}
                              : (oldIndex, newIndex) async {
                                  final id = localPrompts[oldIndex].id;
                                  await ref
                                      .read(
                                        sessionPromptsControllerProvider(
                                          widget.sessionSlug,
                                        ).notifier,
                                      )
                                      .reorderPrompt(id, newIndex);
                                },
                          itemBuilder: (context, index) {
                            final prompt = localPrompts[index];
                            final current = prompt.id == currentPromptId;
                            return _PromptTile(
                              key: _promptKey(prompt.id),
                              prompt: prompt,
                              current: current,
                              panelLayout: widget.embedded,
                              index: index,
                              saving: saving,
                              onEdit: () => _addOrEdit(prompt.id),
                              onSelect: currentRound == null || current
                                  ? null
                                  : () => _setCurrentPrompt(
                                      sessionPromptId: prompt.id,
                                    ),
                              onDelete: () => _deletePrompt(prompt.id),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  widget.embedded ? 20 : 40,
                  16,
                  widget.embedded ? 20 : 40,
                  16,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: saving || prompts.snapshot == null
                        ? null
                        : _addOrEdit,
                    style: SessionButtonStyle.filled(),
                    child: const Text('Add Prompt'),
                  ),
                ),
              ),
            ],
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
    this.panelLayout = false,
    this.index,
    this.saving = false,
    this.onEdit,
    this.onDelete,
    this.onSelect,
  });

  final SessionPromptSchema prompt;
  final bool current;
  final bool panelLayout;
  final int? index;
  final bool saving;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const foreground = Colors.black;
    final dragHandle = SizedBox(
      width: 40,
      height: 40,
      child: Center(
        child: index == null
            ? const TotemIcon(TotemIcons.history, size: 18, color: Colors.black)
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
                        color: Colors.black,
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
                // Mauve on the tinted current-card wash fails AA; use the
                // darker messaging purple on the docked panel.
                color: panelLayout
                    ? AppTheme.messagePurpleText
                    : AppTheme.mauve,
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
                color: panelLayout
                    ? AppTheme.messagePurpleText
                    : AppTheme.mauve,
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
            icon: const TotemIcon(
              TotemIcons.edit,
              size: 18,
              color: Colors.black,
            ),
          ),
        if (onDelete != null)
          IconButton(
            tooltip: 'Delete prompt',
            onPressed: saving ? null : onDelete,
            icon: const TotemIcon(
              TotemIcons.delete,
              size: 18,
              color: Colors.black,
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
            ? AppTheme.mauve.withValues(alpha: 0.16)
            : prompt.consumedRoundNumbers.isNotEmpty
            // On the tinted panel a mauve wash would vanish, so used
            // prompts read as faded cards instead.
            ? panelLayout
                  ? Colors.white.withValues(alpha: 0.6)
                  : AppTheme.mauve.withValues(alpha: 0.05)
            : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: current
            ? Border.all(color: AppTheme.mauve)
            : prompt.consumedRoundNumbers.isNotEmpty
            // 12% mauve vanishes against the tinted panel; bump it there.
            ? Border.all(
                color: AppTheme.mauve.withValues(
                  alpha: panelLayout ? 0.3 : 0.12,
                ),
              )
            : null,
      ),
      child: panelLayout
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
