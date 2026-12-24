import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/providers/compose_to_participants_provider.dart';
import 'package:totem_core/features/messages/providers/session_participants_provider.dart';

import 'package:totem_core/shared/router.dart';
import 'package:totem_core/shared/widgets/code_point_length_limiter.dart';
import 'package:totem_core/shared/totem_icons.dart';

/// Keeper-only screen for composing a message to session participants.
class ComposeToParticipantsScreen extends ConsumerStatefulWidget {
  const ComposeToParticipantsScreen({required this.session, super.key});

  final SessionDetailSchema session;

  @override
  ConsumerState<ComposeToParticipantsScreen> createState() =>
      _ComposeToParticipantsScreenState();
}

class _ComposeToParticipantsScreenState
    extends ConsumerState<ComposeToParticipantsScreen> {
  static const _recipientLimit = 100;
  static const _messageLengthLimit = 4000;
  final _messageController = TextEditingController();
  var _loadingAll = false;
  var _selectAllLimitExceeded = false;
  var _selectAllLoadFailed = false;

  String get _sessionSlug => widget.session.slug;

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) {
        ref
            .read(composeToParticipantsProvider(_sessionSlug).notifier)
            .loadParticipants();
      }
    });
  }

  Future<void> _loadAllParticipants() async {
    if (_loadingAll ||
        ref.read(composeToParticipantsProvider(_sessionSlug)).isSending) {
      return;
    }
    setState(() {
      _loadingAll = true;
      _selectAllLoadFailed = false;
    });
    try {
      final result = await ref
          .read(composeToParticipantsProvider(_sessionSlug).notifier)
          .selectAllParticipants();
      if (!mounted) return;
      setState(() {
        _selectAllLimitExceeded =
            result == SelectAllParticipantsResult.limitExceeded;
        _selectAllLoadFailed = result == SelectAllParticipantsResult.loadFailed;
      });
    } finally {
      if (mounted) setState(() => _loadingAll = false);
    }
  }

  void _toggleRecipient(String id) {
    final provider = composeToParticipantsProvider(_sessionSlug);
    final state = ref.read(provider);
    if (state.isSending) return;
    if (!state.selected.contains(id) &&
        state.selected.length >= _recipientLimit) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select up to 100 participants.')),
      );
      return;
    }
    ref.read(provider.notifier).toggleRecipient(id);
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _sendMessages(BuildContext context) async {
    final provider = composeToParticipantsProvider(_sessionSlug);
    final state = ref.read(provider);
    if (state.isSending) return;
    final selectedCount = state.selected.length;
    final message = _messageController.text.trim();
    if (selectedCount == 0 ||
        selectedCount > _recipientLimit ||
        message.isEmpty ||
        message.runes.length > _messageLengthLimit) {
      return;
    }
    final notifier = ref.read(provider.notifier);
    final success = await notifier.send(message);
    if (!context.mounted) return;
    await _showSendResult(
      context,
      success: success,
      sentCount: selectedCount,
      errorMessage: success
          ? null
          : _bulkSendErrorMessage(notifier.lastSendError),
      canRetry: !_isPermanentBulkSendFailure(notifier.lastSendError),
    );
  }

  Future<void> _retrySend(BuildContext context, int selectedCount) async {
    final notifier = ref.read(
      composeToParticipantsProvider(_sessionSlug).notifier,
    );
    final success = await notifier.retryLastSend();
    if (!context.mounted) return;
    await _showSendResult(
      context,
      success: success,
      sentCount: selectedCount,
      errorMessage: success
          ? null
          : _bulkSendErrorMessage(notifier.lastSendError),
      canRetry: !_isPermanentBulkSendFailure(notifier.lastSendError),
    );
  }

  Future<void> _showSendResult(
    BuildContext context, {
    required bool success,
    required int sentCount,
    String? errorMessage,
    bool canRetry = true,
  }) => showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.5),
    barrierDismissible: false,
    builder: (_) => _SendResultDialog(
      success: success,
      sentCount: success ? sentCount : 0,
      sessionName: widget.session.space.title,
      errorMessage: errorMessage,
      canRetry: canRetry,
      onGoToMessages: () {
        Navigator.of(context).pop();
        context.go(RouteNames.messages);
      },
      onRetry: () {
        Navigator.of(context).pop();
        _retrySend(context, sentCount);
      },
      onDismiss: () => Navigator.of(context).pop(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final composeState = ref.watch(composeToParticipantsProvider(_sessionSlug));
    final participants = ref.watch(sessionParticipantsProvider(_sessionSlug));
    if (!participants.hasLoaded &&
        !participants.isLoading &&
        participants.error == null) {
      Future.microtask(
        () => ref
            .read(composeToParticipantsProvider(_sessionSlug).notifier)
            .loadParticipants(),
      );
    }
    final selectedCount = composeState.selected.length;
    final sessionName = widget.session.space.title;

    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: Column(
        children: [
          _NavBar(),
          const Divider(height: 1, thickness: 1, color: AppTheme.divider),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 20, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Description
                  Text(
                    'This message will be sent to '
                    '${_participantCountLabel(selectedCount)} '
                    'in $sessionName as individual conversations.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppTheme.textMuted,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Recipients card
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsetsDirectional.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x08000000),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                        BoxShadow(
                          color: Color(0x0D000000),
                          blurRadius: 3,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TO',
                          style: TextStyle(
                            color: AppTheme.messagePurple,
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                            letterSpacing: 1.5,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        if (participants.isLoading && !participants.hasLoaded)
                          const Center(child: CircularProgressIndicator())
                        else if (participants.error != null &&
                            participants.items.isEmpty)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Could not load participants.'),
                              TextButton(
                                onPressed: () => ref
                                    .read(
                                      composeToParticipantsProvider(
                                        _sessionSlug,
                                      ).notifier,
                                    )
                                    .loadParticipants(),
                                child: const Text('Retry'),
                              ),
                            ],
                          )
                        else if (participants.items.isEmpty)
                          const Text('No participants found.')
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${composeState.selected.length} selected · up to 100',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed:
                                    composeState.isSending ||
                                        _loadingAll ||
                                        participants.isLoading
                                    ? null
                                    : _loadAllParticipants,
                                child: Text(
                                  _loadingAll ? 'Loading…' : 'Select all',
                                ),
                              ),
                            ],
                          ),
                          if (_selectAllLoadFailed)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: Text(
                                'Could not load every participant. Your selection was not changed.',
                              ),
                            ),
                          if (_selectAllLimitExceeded)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 8),
                              child: Text(
                                'All participants cannot be selected: the server limit is 100. Select up to 100 participants to send.',
                              ),
                            ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: participants.items
                                .where(
                                  (participant) => participant.slug != null,
                                )
                                .map(
                                  (participant) => _RecipientChip(
                                    label: participant.name,
                                    selected: composeState.selected.contains(
                                      participant.slug,
                                    ),
                                    onTap: composeState.isSending || _loadingAll
                                        ? null
                                        : () => _toggleRecipient(
                                            participant.slug!,
                                          ),
                                  ),
                                )
                                .toList(),
                          ),
                          if (participants.error != null)
                            const Padding(
                              padding: EdgeInsets.only(top: 8),
                              child: Text('Could not load more participants.'),
                            ),
                          if (participants.items.length < participants.count)
                            TextButton(
                              onPressed:
                                  composeState.isSending ||
                                      participants.isLoading
                                  ? null
                                  : () => ref
                                        .read(
                                          composeToParticipantsProvider(
                                            _sessionSlug,
                                          ).notifier,
                                        )
                                        .loadParticipants(),
                              child: participants.isLoading
                                  ? const SizedBox.square(
                                      dimension: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('Load more participants'),
                            ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Compose box
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 160),
                    padding: const EdgeInsetsDirectional.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.divider),
                    ),
                    child: TextField(
                      controller: _messageController,
                      enabled: !composeState.isSending,
                      maxLines: null,
                      maxLength: _messageLengthLimit,
                      inputFormatters: [
                        codePointLengthLimiter(_messageLengthLimit),
                      ],
                      onChanged: (_) => setState(() {}),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: AppTheme.textHeading,
                        fontSize: 16,
                        height: 1.5,
                      ),
                      decoration: InputDecoration.collapsed(
                        hintText: 'Write your message…',
                        hintStyle: theme.textTheme.bodyLarge?.copyWith(
                          color: AppTheme.textMuted,
                          fontSize: 16,
                          height: 1.5,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Action buttons
                  Row(
                    spacing: 12,
                    children: [
                      // Cancel
                      OutlinedButton(
                        onPressed: () => context.pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.mauve,
                          side: const BorderSide(color: AppTheme.mauve),
                          shape: const StadiumBorder(),
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(
                            fontFamily: AppTheme.fontFamilySans,
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                            height: 1.3,
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),

                      // Send
                      Expanded(
                        child: ElevatedButton(
                          onPressed:
                              selectedCount == 0 ||
                                  selectedCount > _recipientLimit ||
                                  _messageController.text.trim().isEmpty ||
                                  _messageController.text.runes.length >
                                      _messageLengthLimit ||
                                  composeState.isSending
                              ? null
                              : () => _sendMessages(context),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.mauve,
                            foregroundColor: AppTheme.white,
                            disabledBackgroundColor: AppTheme.mauve.withValues(
                              alpha: 0.4,
                            ),
                            shape: const StadiumBorder(),
                            padding: const EdgeInsetsDirectional.symmetric(
                              horizontal: 24,
                              vertical: 14,
                            ),
                            elevation: 0,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            textStyle: const TextStyle(
                              fontFamily: AppTheme.fontFamilySans,
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                              height: 1.3,
                            ),
                          ),
                          child: composeState.isSending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppTheme.white,
                                  ),
                                )
                              : Text(
                                  'Send to ${_participantCountLabel(selectedCount)}',
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Container(
        color: AppTheme.surfaceCard,
        height: 52,
        padding: const EdgeInsetsDirectional.only(start: 12, end: 20),
        child: Row(
          children: [
            IconButton(
              onPressed: () => context.pop(),
              icon: const TotemIcon(
                TotemIcons.arrowBack,
                size: 18,
                color: AppTheme.textHeading,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              'Message Participants',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppTheme.textHeading,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SendResultDialog extends StatelessWidget {
  const _SendResultDialog({
    required this.success,
    required this.sentCount,
    required this.sessionName,
    required this.errorMessage,
    required this.canRetry,
    required this.onGoToMessages,
    required this.onRetry,
    required this.onDismiss,
  });

  final bool success;
  final int sentCount;
  final String sessionName;
  final String? errorMessage;
  final bool canRetry;
  final VoidCallback onGoToMessages;
  final VoidCallback onRetry;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Dialog(
      backgroundColor: AppTheme.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(24, 32, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Icon
            _ResultIcon(success: success),

            const SizedBox(height: 16),

            // Title
            Text(
              success ? 'Messages Sent!' : 'Something Went Wrong',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                color: AppTheme.textHeading,
                fontWeight: FontWeight.w600,
                fontSize: 21,
                height: 1.2,
              ),
            ),

            const SizedBox(height: 8),

            // Body
            Text(
              success
                  ? 'Your message was sent to '
                        '${_participantCountLabel(sentCount)} '
                        'in $sessionName as individual conversations.'
                  : errorMessage ??
                        'We couldn\'t send your message. Please try again.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textMuted,
                fontSize: 16,
                height: 1.5,
              ),
            ),

            const SizedBox(height: 16),

            const Divider(height: 1, thickness: 1, color: AppTheme.divider),

            const SizedBox(height: 16),

            // Action button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: success
                    ? onGoToMessages
                    : canRetry
                    ? onRetry
                    : onDismiss,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.mauve,
                  foregroundColor: AppTheme.white,
                  shape: const StadiumBorder(),
                  minimumSize: const Size.fromHeight(50),
                  elevation: 0,
                  textStyle: const TextStyle(
                    fontFamily: AppTheme.fontFamilySans,
                    fontWeight: FontWeight.w600,
                    fontSize: 18,
                    height: 1.2,
                  ),
                ),
                child: Text(
                  success
                      ? 'Go to Messages'
                      : canRetry
                      ? 'Try Again'
                      : 'Dismiss',
                ),
              ),
            ),
            if (!success && canRetry)
              TextButton(onPressed: onDismiss, child: const Text('Dismiss')),
          ],
        ),
      ),
    );
  }
}

class _ResultIcon extends StatelessWidget {
  const _ResultIcon({required this.success});

  final bool success;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 64,
      height: 64,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: success ? AppTheme.messageSuccessBg : AppTheme.messageErrorBg,
        shape: BoxShape.circle,
      ),
      child: TotemIcon(
        success ? TotemIcons.checkmark : TotemIcons.close,
        color: success
            ? AppTheme.messageSuccessIcon
            : AppTheme.messageErrorIcon,
        size: 32,
      ),
    );
  }
}

bool _isPermanentBulkSendFailure(Object? error) {
  final statusCode = switch (error) {
    ApiError<dynamic, dynamic>(statusCode: final status) => status,
    AppDataException(code: final code?) => int.tryParse(
      code.startsWith('HTTP_ERROR_') ? code.substring(11) : '',
    ),
    _ => null,
  };
  return statusCode == 400 || statusCode == 422;
}

String _bulkSendErrorMessage(Object? error) {
  if (error is AppNetworkException) {
    return 'We couldn\'t reach the server. Check your connection and try again.';
  }
  final statusCode = switch (error) {
    ApiError<dynamic, dynamic>(statusCode: final status) => status,
    AppDataException(code: final code?) => int.tryParse(
      code.startsWith('HTTP_ERROR_') ? code.substring(11) : '',
    ),
    _ => null,
  };
  return switch (statusCode) {
    400 || 422 => 'Please check your message and recipient selection.',
    401 => 'Your session expired. Please sign in again.',
    403 || 404 => 'Messaging is unavailable for this session or recipient.',
    int status when status == 408 || status >= 500 =>
      'The server is temporarily unavailable. Please try again.',
    429 => 'You\'re sending messages too quickly. Please try again shortly.',
    _ => 'We couldn\'t send your message. Please try again.',
  };
}

String _participantCountLabel(int count) =>
    count == 1 ? '1 participant' : '$count participants';

class _RecipientChip extends StatelessWidget {
  const _RecipientChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsetsDirectional.only(
          start: 10,
          end: 12,
          top: 6,
          bottom: 6,
        ),
        decoration: BoxDecoration(
          color: selected ? AppTheme.messagePurple : AppTheme.messagePurpleBg,
          borderRadius: BorderRadius.circular(100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            if (selected)
              const TotemIcon(
                TotemIcons.checkmark,
                color: AppTheme.white,
                size: 12,
              ),
            Text(
              label,
              style: TextStyle(
                color: selected ? AppTheme.white : AppTheme.messageChipText,
                fontSize: 12,
                fontWeight: FontWeight.w400,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
