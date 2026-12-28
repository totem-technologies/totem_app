import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_widgetbook/design/screens/messages/catalog_messages_data.dart';
import 'package:totem_widgetbook/design/screens/messages/messages_screen.dart';
import 'package:totem_widgetbook/design/screens/messages/messages_tab_shell.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';
part 'messages.stories.g.dart';

/// Lets the conversations or thread future finish before a snapshot.
Future<void> _settleLoad(WidgetTester tester, _Args args) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

/// The Messages tab of the main app, outside a session.
const component = ComponentMeta(path: 'Screens/messages');

const meta = Meta(MessagesScreen.new, argsType: MessagesInput.new);

class MessagesInput {
  const MessagesInput({this.empty = false});

  /// Shows the empty inbox with the recommended Keepers.
  final bool empty;
}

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
          CatalogMessagesRepository(empty: args.empty),
        ),
        inboxUnreadProvider(
          'catalog',
        ).overrideWith(() => CatalogInboxNotifier(args.empty)),
      ],
      child: MessagesTabShell(child: child),
    ),
    args,
  ),
  builder: (context, args) => const MessagesScreen(),
);

List<_Scenario> _largeScreenScenarios() => [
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
];

/// The Messages inbox on a large phone and on tablets.
final $Inbox = _Story(
  name: 'Inbox',
  modes: [ViewportMode(_largePhone)],
  scenarios: _largeScreenScenarios(),
);

/// The empty Messages inbox, with the recommended Keepers.
final $InboxEmpty = _Story(
  name: 'Inbox, empty',
  modes: [ViewportMode(_largePhone)],
  args: _Args(empty: BoolArg(true)),
  scenarios: _largeScreenScenarios(),
);
