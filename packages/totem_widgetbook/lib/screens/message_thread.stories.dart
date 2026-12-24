import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/core/api/api_client/models/conversation_summary_schema.dart';
import 'package:totem_widgetbook/design/screens/messages/catalog_messages_data.dart';
import 'package:totem_widgetbook/design/screens/messages/thread_screen.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';
part 'message_thread.stories.g.dart';

/// Lets the conversations or thread future finish before a snapshot.
Future<void> _settleLoad(WidgetTester tester, _Args args) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// `RouteNames.messageThread(':conversationId')`: a conversation opened
/// from the Messages tab.
const component = ComponentMeta(path: 'Screens/messages/:conversationId');

const meta = Meta(ThreadScreen.new);

/// A large phone, iPhone Pro Max class.
const _largePhone = ViewportData(
  name: 'Large Phone 430',
  width: 430,
  height: 932,
  pixelRatio: 3,
  platform: TargetPlatform.iOS,
  safeAreas: EdgeInsets.only(top: 59, bottom: 34),
);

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
      ],
      child: child,
    ),
    args,
  ),
  builder: (context, args) => ThreadScreen(
    conversationId: args.conversationId,
    conversation: args.conversation,
    showBackButton: args.showBackButton,
    showHeaderDivider: args.showHeaderDivider,
  ),
);

/// The conversation with Vanessa on a large phone and on tablets. It is
/// pushed above the tab bar, so it has no bottom navigation.
final $Conversation = _Story(
  name: 'Conversation',
  modes: [ViewportMode(_largePhone)],
  args: _Args.fixed(
    conversationId: catalogConversationId,
    conversation: catalogOpenConversation,
  ),
  scenarios: [
    _Scenario(
      name: 'Large Phone 430',
      modes: [ViewportMode(_largePhone)],
      run: _settleLoad,
    ),
    _Scenario(
      name: 'Tablet Portrait 768×1024',
      modes: [ViewportMode(_tabletPortrait)],
      run: _settleLoad,
    ),
    _Scenario(
      name: 'Tablet Landscape 1024×768',
      modes: [ViewportMode(TotemViewports.tabletLandscape)],
      run: _settleLoad,
    ),
  ],
);
