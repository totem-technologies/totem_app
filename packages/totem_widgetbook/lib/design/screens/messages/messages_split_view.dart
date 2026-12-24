import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';
import 'package:totem_core/shared/totem_icons.dart';

import 'messages_screen.dart';
import 'thread_screen.dart';

/// Widgetbook prototype: the Messages tab as a split view on wide tablets,
/// with the conversation list on the left and the open thread on the right,
/// following WhatsApp's layout structure in Totem's own style.
///
/// Meant to sit inside [MessagesTabShell], so the bottom tab bar stays.
class MessagesSplitView extends StatefulWidget {
  const MessagesSplitView({this.initiallySelected, super.key});

  /// Conversation open on the right at first; null shows the placeholder.
  final ConversationSummarySchema? initiallySelected;

  /// Width of the conversation list pane.
  static const double listPaneWidth = 360;

  @override
  State<MessagesSplitView> createState() => _MessagesSplitViewState();
}

class _MessagesSplitViewState extends State<MessagesSplitView> {
  ConversationSummarySchema? _selected;

  @override
  void initState() {
    super.initState();
    _selected = widget.initiallySelected;
  }

  @override
  void didUpdateWidget(MessagesSplitView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Follows the story arg when it changes; taps still pick freely.
    if (widget.initiallySelected?.id != oldWidget.initiallySelected?.id) {
      _selected = widget.initiallySelected;
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: MessagesSplitView.listPaneWidth,
          child: MessagesScreen(
            splitPane: true,
            selectedConversationId: selected?.id,
            onConversationTap: (conversation) =>
                setState(() => _selected = conversation),
            reserveBottomNavSpace: true,
          ),
        ),
        const VerticalDivider(width: 1, thickness: 1, color: AppTheme.divider),
        Expanded(
          // The composer keeps itself above the tab bar through its own
          // bottom SafeArea, which already includes the tab bar height.
          child: selected == null
              ? const _NoConversationSelected()
              : ThreadScreen(
                  key: ValueKey(selected.id),
                  conversationId: selected.id,
                  conversation: selected,
                  showBackButton: false,
                  showHeaderDivider: true,
                ),
        ),
      ],
    );
  }
}

/// Right pane when no conversation is open.
class _NoConversationSelected extends StatelessWidget {
  const _NoConversationSelected();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.cream,
      body: Column(
        children: [
          Container(
            decoration: const BoxDecoration(
              color: AppTheme.surfaceCard,
              border: Border(
                bottom: BorderSide(color: AppTheme.divider, width: 1),
              ),
            ),
            padding: EdgeInsetsDirectional.only(
              top: MediaQuery.paddingOf(context).top,
            ),
            child: const SizedBox(height: 56, width: double.infinity),
          ),
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    alignment: Alignment.center,
                    decoration: const BoxDecoration(
                      color: AppTheme.messagePurpleLight,
                      shape: BoxShape.circle,
                    ),
                    child: const TotemIcon(
                      TotemIcons.messages,
                      size: 32,
                      color: AppTheme.mauve,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Select a conversation',
                    style: TextStyle(
                      color: AppTheme.textHeading,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Choose a conversation from the list to read and reply.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppTheme.textMuted,
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                    ),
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
