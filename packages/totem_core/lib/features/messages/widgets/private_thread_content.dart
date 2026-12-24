import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/shared/totem_icons.dart';
import 'package:totem_core/shared/widgets/chat/message_bubble.dart';
import 'package:totem_core/shared/widgets/chat/message_input_bar.dart';
import 'package:totem_core/shared/widgets/loading_indicator.dart';

/// Complete private-conversation UI backed by the shared thread provider.
class PrivateThreadContent extends ConsumerWidget {
  const PrivateThreadContent({
    required this.conversationId,
    required this.canSend,
    this.sessionSlug,
    this.controller,
    this.draftController,
    this.padding = EdgeInsets.zero,
    this.itemSpacing = 0,
    this.reverse = true,
    this.footer,
    this.composerHint = 'Type a message...',
    super.key,
  });

  final String conversationId;
  final bool canSend;
  final String? sessionSlug;
  final ScrollController? controller;
  final TextEditingController? draftController;
  final EdgeInsetsGeometry padding;
  final double itemSpacing;
  final bool reverse;
  final Widget? footer;
  final String composerHint;

  Future<void> _showMessageActions(
    BuildContext context,
    WidgetRef ref,
    MessageSchema message,
    String action,
  ) async {
    final notifier = ref.read(threadProvider(conversationId).notifier);
    try {
      if (action == 'delete') {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Delete message?'),
            content: const Text('This message will be deleted for everyone.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirmed == true) await notifier.delete(message.id);
        return;
      }

      var draft = message.text ?? '';
      final editedText = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Edit message'),
          content: TextFormField(
            autofocus: true,
            initialValue: draft,
            onChanged: (value) => draft = value,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, draft.trim()),
              child: const Text('Save'),
            ),
          ],
        ),
      );
      if (!context.mounted || editedText == null || editedText.isEmpty) return;
      await notifier.edit(message.id, editedText);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not update message.')),
        );
      }
    }
  }

  Future<void> _correctPendingMessage(
    BuildContext context,
    WidgetRef ref,
    PendingMessage message,
  ) async {
    var text = message.text;
    final correctedText = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Edit unsent message'),
          content: TextFormField(
            autofocus: true,
            initialValue: text,
            maxLength: MessageInputBar.maxMessageLength,
            onChanged: (value) => setState(() => text = value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed:
                  text.trim().isEmpty ||
                      text.runes.length > MessageInputBar.maxMessageLength
                  ? null
                  : () => Navigator.pop(context, text.trim()),
              child: const Text('Send'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || correctedText == null) return;
    if (correctedText.trim().isEmpty ||
        correctedText.runes.length > MessageInputBar.maxMessageLength) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a message within the length limit.'),
        ),
      );
      return;
    }

    if (!context.mounted) return;
    final notifier = ref.read(threadProvider(conversationId).notifier);
    try {
      final accepted = await notifier.send(
        correctedText,
        sessionSlug: message.sessionSlug,
      );
      if (!context.mounted) return;
      if (accepted) {
        notifier.discardPendingMessage(message.clientMessageId);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This message cannot be sent as written. Edit it or discard it.',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_failureFeedback(error, permanentFailure: false)),
        ),
      );
    }
  }

  String _sendFailureFeedback(Object error) =>
      _failureFeedback(error, permanentFailure: error is ArgumentError);

  String _failureFeedback(Object error, {required bool permanentFailure}) {
    final statusCode = switch (error) {
      ApiError<dynamic, dynamic>(:final statusCode) => statusCode,
      AppException(code: final code?) => int.tryParse(
        code.startsWith('HTTP_ERROR_') ? code.substring(11) : '',
      ),
      _ => null,
    };
    if (statusCode == 429) {
      return 'You are sending messages too quickly. Try again shortly.';
    }
    if (statusCode == 400 || statusCode == 422) {
      return 'This message cannot be sent as written. Edit it or discard it.';
    }
    if (statusCode == 401 ||
        statusCode == 403 ||
        statusCode == 404 ||
        error is AppAuthException) {
      return 'This conversation is no longer available for sending messages.';
    }
    if ((statusCode != null && statusCode >= 500) ||
        error is AppNetworkException) {
      return 'Messaging is temporarily unavailable. Please try again later.';
    }
    if (permanentFailure) {
      return 'This message cannot be sent as written. Edit it or discard it.';
    }
    return 'Message failed to send. Check your connection and retry.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(threadProvider(conversationId));
    final notifier = ref.read(threadProvider(conversationId).notifier);
    final currentUserSlug = ref.watch(authControllerProvider).user?.slug.value;
    final ambientTextColor =
        DefaultTextStyle.of(context).style.color ??
        Theme.of(context).colorScheme.onSurface;
    final isLightRoomBackground =
        ThemeData.estimateBrightnessForColor(ambientTextColor) ==
        Brightness.dark;
    final menuForegroundColor = isLightRoomBackground
        ? AppTheme.textHeading
        : AppTheme.white;
    final menuBackgroundColor = isLightRoomBackground
        ? AppTheme.surfaceCard
        : AppTheme.slate;
    final pending = notifier.pendingMessages;
    final sendEnabled =
        (notifier.canSend ?? canSend) &&
        messages.hasValue &&
        !messages.hasError &&
        notifier.loadedAccountSlug == currentUserSlug &&
        !notifier.isRevoked;

    return Column(
      children: [
        Expanded(
          child: notifier.loadedAccountSlug != currentUserSlug
              ? messages.hasError
                    ? const Center(child: Text('Could not load messages.'))
                    : const LoadingIndicator()
              : messages.when(
                  skipLoadingOnReload: true,
                  skipError: true,
                  loading: () => const LoadingIndicator(),
                  error: (_, _) =>
                      const Center(child: Text('Could not load messages.')),
                  data: (items) {
                    final itemIndices = <Key, int>{
                      for (var index = 0; index < pending.length; index++)
                        ValueKey(('pending', pending[index].clientMessageId)):
                            index,
                      for (var index = 0; index < items.length; index++)
                        ValueKey(('message', items[index].id)):
                            pending.length + index,
                      if (footer != null)
                        const ValueKey('footer'): items.length + pending.length,
                    };
                    return NotificationListener<ScrollNotification>(
                      onNotification: (notification) {
                        if (notification.metrics.extentAfter < 200) {
                          unawaited(
                            notifier.loadMore().catchError((_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Could not load older messages.',
                                    ),
                                  ),
                                );
                              }
                            }),
                          );
                        }
                        return false;
                      },
                      child: ListView.builder(
                        controller: controller,
                        reverse: reverse,
                        padding: padding,
                        findChildIndexCallback: (key) => itemIndices[key],
                        itemCount:
                            items.length +
                            pending.length +
                            (footer == null ? 0 : 1),
                        itemBuilder: (context, index) {
                          if (index == items.length + pending.length) {
                            return KeyedSubtree(
                              key: const ValueKey('footer'),
                              child: footer!,
                            );
                          }
                          if (index < pending.length) {
                            final message = pending[index];
                            return Padding(
                              key: ValueKey((
                                'pending',
                                message.clientMessageId,
                              )),
                              padding: EdgeInsetsDirectional.only(
                                bottom: itemSpacing,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  MessageBubble(
                                    text: message.text,
                                    timestamp: DateFormat.jm().format(
                                      message.sentAt.toLocal(),
                                    ),
                                    isOwn: true,
                                  ),
                                  if (message.failed &&
                                      message.permanentFailure)
                                    Wrap(
                                      spacing: 8,
                                      children: [
                                        TextButton(
                                          onPressed: () => unawaited(
                                            _correctPendingMessage(
                                              context,
                                              ref,
                                              message,
                                            ),
                                          ),
                                          child: const Text('Edit'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              notifier.discardPendingMessage(
                                                message.clientMessageId,
                                              ),
                                          child: const Text('Discard'),
                                        ),
                                      ],
                                    )
                                  else if (message.failed)
                                    TextButton.icon(
                                      onPressed: () => unawaited(
                                        notifier
                                            .retry(message.clientMessageId)
                                            .catchError((Object error) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      _failureFeedback(
                                                        error,
                                                        permanentFailure: false,
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              }
                                            }),
                                      ),
                                      icon: const Icon(Icons.refresh),
                                      label: const Text('Retry'),
                                    ),
                                ],
                              ),
                            );
                          }
                          final message = items[index - pending.length];
                          final isOwn =
                              currentUserSlug != null &&
                              message.senderId == currentUserSlug;
                          final canShowActions =
                              isOwn && message.deletedAt.value == null;
                          final bubble = MessageBubble(
                            text: message.deletedAt.value == null
                                ? message.text ?? 'This message is unavailable.'
                                : 'Message deleted',
                            edited:
                                message.deletedAt.value == null &&
                                message.editedAt.value != null,
                            deleted: message.deletedAt.value != null,
                            timestamp: DateFormat.jm().format(
                              message.sentAt.toLocal(),
                            ),
                            isOwn: isOwn,
                          );
                          if (!canShowActions) {
                            return Padding(
                              key: ValueKey(('message', message.id)),
                              padding: EdgeInsetsDirectional.only(
                                bottom: itemSpacing,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [bubble],
                              ),
                            );
                          }
                          return Padding(
                            key: ValueKey(('message', message.id)),
                            padding: EdgeInsetsDirectional.only(
                              bottom: itemSpacing,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                MenuAnchor(
                                  menuChildren: [
                                    MenuItemButton(
                                      style: MenuItemButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        foregroundColor: menuForegroundColor,
                                        padding:
                                            const EdgeInsetsDirectional.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                        textStyle: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      leadingIcon: TotemIcon(
                                        TotemIcons.edit,
                                        color: menuForegroundColor,
                                      ),
                                      onPressed: () => _showMessageActions(
                                        context,
                                        ref,
                                        message,
                                        'edit',
                                      ),
                                      child: const Text('Edit message'),
                                    ),
                                    MenuItemButton(
                                      style: MenuItemButton.styleFrom(
                                        backgroundColor: Colors.transparent,
                                        foregroundColor: menuForegroundColor,
                                        padding:
                                            const EdgeInsetsDirectional.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                        textStyle: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      leadingIcon: TotemIcon(
                                        TotemIcons.delete,
                                        color: menuForegroundColor,
                                      ),
                                      onPressed: () => _showMessageActions(
                                        context,
                                        ref,
                                        message,
                                        'delete',
                                      ),
                                      child: const Text('Delete message'),
                                    ),
                                  ],
                                  style: MenuStyle(
                                    alignment: AlignmentDirectional.centerStart,
                                    backgroundColor: WidgetStatePropertyAll(
                                      menuBackgroundColor,
                                    ),
                                    shape: const WidgetStatePropertyAll(
                                      RoundedRectangleBorder(
                                        borderRadius: BorderRadius.all(
                                          Radius.circular(16),
                                        ),
                                      ),
                                    ),
                                    elevation: const WidgetStatePropertyAll(0),
                                    padding: const WidgetStatePropertyAll(
                                      EdgeInsetsDirectional.zero,
                                    ),
                                    minimumSize: const WidgetStatePropertyAll(
                                      Size(170, 0),
                                    ),
                                  ),
                                  builder: (context, controller, _) =>
                                      MessageBubble(
                                        text: message.deletedAt.value == null
                                            ? message.text ??
                                                  'This message is unavailable.'
                                            : 'Message deleted',
                                        edited:
                                            message.deletedAt.value == null &&
                                            message.editedAt.value != null,
                                        deleted:
                                            message.deletedAt.value != null,
                                        timestamp: DateFormat.jm().format(
                                          message.sentAt.toLocal(),
                                        ),
                                        isOwn: isOwn,
                                        actionOpen: controller.isOpen,
                                        onSecondaryTap: controller.open,
                                        action: IconButton(
                                          tooltip: 'Message actions',
                                          onPressed: controller.open,
                                          icon: TotemIcon(
                                            TotemIcons.more,
                                            color: menuForegroundColor,
                                          ),
                                        ),
                                        onLongPress: controller.open,
                                      ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
        ),
        MessageInputBar(
          controller: draftController,
          enabled: sendEnabled,
          hintText: composerHint,
          onSend: sendEnabled
              ? (text) async {
                  try {
                    final accepted = await notifier.send(
                      text,
                      sessionSlug: sessionSlug,
                    );
                    if (!accepted && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'This message cannot be sent as written. Edit it or discard it.',
                          ),
                        ),
                      );
                    }
                    return accepted;
                  } catch (error) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(_sendFailureFeedback(error))),
                      );
                    }
                    return false;
                  }
                }
              : null,
        ),
      ],
    );
  }
}
