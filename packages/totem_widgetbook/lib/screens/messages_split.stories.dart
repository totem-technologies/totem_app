import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_widgetbook/design/screens/messages/catalog_messages_data.dart';
import 'package:totem_widgetbook/design/screens/messages/messages_split_view.dart';
import 'package:totem_widgetbook/design/screens/messages/messages_tab_shell.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'messages_split.stories.g.dart';

/// Lets the conversations and thread futures finish before a snapshot.
Future<void> _settleLoad(WidgetTester tester, _Args args) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

const component = ComponentMeta(path: 'Screens/messages');

const meta = Meta(MessagesSplitView.new, argsType: MessagesSplitInput.new);

class MessagesSplitInput {
  const MessagesSplitInput({this.conversationOpen = true});

  /// Opens Vanessa's conversation on the right. Off shows the placeholder.
  final bool conversationOpen;
}

/// Tablet in portrait. The shared Tablet viewport is 768 × 760.
const _tabletPortrait = ViewportData(
  name: 'Tablet Portrait 768×1024',
  width: 768,
  height: 1024,
  pixelRatio: 2,
  platform: TargetPlatform.iOS,
);

final defaults = _Defaults(
  setup: (context, child, args) => Story.defaultSetup(
    context,
    ProviderScope(
      overrides: [
        messagesRepositoryProvider.overrideWithValue(
          CatalogMessagesRepository(empty: false),
        ),
        inboxUnreadProvider(
          'catalog',
        ).overrideWith(() => CatalogInboxNotifier(false)),
      ],
      child: MessagesTabShell(child: child),
    ),
    args,
  ),
  builder: (context, args) => MessagesSplitView(
    initiallySelected: args.conversationOpen ? catalogOpenConversation : null,
  ),
);

List<_Scenario> _tabletScenarios({required bool conversationOpen}) => [
  _Scenario(
    name: 'Tablet Landscape 1024×768',
    modes: [ViewportMode(TotemViewports.tabletLandscape)],
    args: _Args.fixed(conversationOpen: conversationOpen),
    run: _settleLoad,
  ),
  _Scenario(
    name: 'Tablet Portrait 768×1024',
    modes: [ViewportMode(_tabletPortrait)],
    args: _Args.fixed(conversationOpen: conversationOpen),
    run: _settleLoad,
  ),
];

/// Split view with Vanessa's conversation open on the right.
final $Split = _Story(
  name: 'Split view',
  modes: [ViewportMode(TotemViewports.tabletLandscape)],
  scenarios: _tabletScenarios(conversationOpen: true),
);

/// Split view with no conversation selected.
final $SplitNoneSelected = _Story(
  name: 'Split view, none selected',
  modes: [ViewportMode(TotemViewports.tabletLandscape)],
  args: _Args(conversationOpen: BoolArg(false)),
  scenarios: _tabletScenarios(conversationOpen: false),
);
