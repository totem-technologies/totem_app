import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/messages/models/message.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/shared/widgets/chat/message_bubble.dart';
import 'package:totem_core/shared/widgets/chat/message_input_bar.dart';

/// Complete private-conversation UI backed by the shared thread provider.
class PrivateThreadContent extends ConsumerWidget {
  const PrivateThreadContent({
    required this.conversationId,
    required this.canSend,
    this.sessionSlug,
    this.controller,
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
  final EdgeInsetsGeometry padding;
  final double itemSpacing;
  final bool reverse;
  final Widget? footer;
  final String composerHint;

  Future<void> _showMessageActions(
    BuildContext context,
    WidgetRef ref,
    Message message,
  ) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit message'),
              onTap: () => Navigator.pop(context, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Delete message'),
              onTap: () => Navigator.pop(context, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted || action == null) return;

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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final messages = ref.watch(threadProvider(conversationId));
    final notifier = ref.read(threadProvider(conversationId).notifier);
    final sendEnabled =
        canSend &&
        messages.hasValue &&
        !messages.hasError &&
        !notifier.isRevoked;

    return Column(
      children: [
        Expanded(
          child: messages.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) =>
                const Center(child: Text('Could not load messages.')),
            data: (items) => NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.metrics.extentAfter < 200) {
                  unawaited(
                    notifier.loadMore().catchError((_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Could not load older messages.'),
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
                itemCount: items.length + (footer == null ? 0 : 1),
                itemBuilder: (context, index) {
                  if (index == items.length) return footer!;
                  final message = items[index];
                  final bubble = MessageBubble(
                    text: message.deletedAt != null
                        ? 'Message deleted'
                        : '${message.text ?? 'This message is unavailable.'}${message.editedAt != null ? ' (edited)' : ''}',
                    timestamp: DateFormat.jm().format(message.sentAt),
                    isOwn: message.isOwn,
                    onLongPress:
                        message.isOwn &&
                            message.deletedAt == null &&
                            message.status == MessageDeliveryStatus.sent
                        ? () => _showMessageActions(context, ref, message)
                        : null,
                  );
                  return Padding(
                    padding: EdgeInsetsDirectional.only(bottom: itemSpacing),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        bubble,
                        if (message.status == MessageDeliveryStatus.pending)
                          const Padding(
                            padding: EdgeInsetsDirectional.only(top: 4),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox.square(
                                  dimension: 12,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                SizedBox(width: 6),
                                Text('Sending…'),
                              ],
                            ),
                          ),
                        if (message.status == MessageDeliveryStatus.failed)
                          TextButton.icon(
                            onPressed: message.clientMessageId == null
                                ? null
                                : () => unawaited(
                                    notifier
                                        .retry(message.clientMessageId)
                                        .catchError((_) {
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'Message failed to send.',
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
                },
              ),
            ),
          ),
        ),
        MessageInputBar(
          enabled: sendEnabled,
          hintText: composerHint,
          onSend: sendEnabled
              ? (text) async {
                  try {
                    await notifier.send(text, sessionSlug: sessionSlug);
                    return true;
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Message failed to send. Retry it in the conversation.',
                          ),
                        ),
                      );
                    }
                    return true;
                  }
                }
              : null,
        ),
      ],
    );
  }
}
