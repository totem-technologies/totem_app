import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_app/features/messages/screens/compose_to_participants_screen.dart';
import 'package:totem_app/features/messages/screens/new_message_screen.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/providers/is_current_user_keeper_provider.dart';
import 'package:totem_core/shared/router.dart';

SessionDetailSchema _composeSession() => SessionDetailSchema(
  slug: 'same-session',
  title: 'Test session',
  space: MobileSpaceDetailSchema(
    slug: 'test-space',
    title: 'Test Space',
    imageLink: null,
    shortDescription: '',
    content: '',
    category: null,
    recurring: null,
    author: PublicUserSchema(
      profileAvatarType: ProfileAvatarTypeEnum.td,
      dateCreated: DateTime(2024),
      name: Omittable('Keeper'),
      slug: Omittable('keeper'),
      profileAvatarSeed: 'seed',
    ),
    subscribers: 0,
    price: 0,
    nextEvents: const [],
  ),
  content: '',
  seatsLeft: 5,
  duration: 60,
  start: DateTime(2025),
  attending: false,
  open: true,
  started: false,
  cancelled: false,
  joinable: false,
  ended: false,
  rsvpUrl: '',
  joinUrl: null,
  subscribeUrl: '',
  calLink: '',
  subscribed: null,
  userTimezone: null,
  meetingProvider: MeetingProviderEnum.livekit,
);

void main() {
  testWidgets(
    'simultaneous compose screens for one session keep recipient selection local',
    (tester) async {
      final session = _composeSession();
      var activeScreen = 0;
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: StatefulBuilder(
              builder: (context, setState) {
                return Column(
                  children: [
                    TextButton(
                      onPressed: () => setState(() => activeScreen = 1),
                      child: const Text('Second compose screen'),
                    ),
                    Expanded(
                      child: IndexedStack(
                        index: activeScreen,
                        children: [
                          ComposeToParticipantsScreen(session: session),
                          ComposeToParticipantsScreen(session: session),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      await tester.tap(find.text('Emily').first);
      await tester.pump();

      check(
        tester.widgetList(find.text('Send to 7 participants')),
      ).length.equals(1);

      await tester.tap(find.text('Second compose screen'));
      await tester.pump();

      check(
        tester.widgetList(find.text('Send to 8 participants')),
      ).length.equals(1);
    },
  );

  testWidgets('new message shows the participant variant for keepers', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          isCurrentMessagingUserKeeperProvider.overrideWith((ref) => true),
        ],
        child: const MaterialApp(home: NewMessageScreen()),
      ),
    );

    check(tester.widgetList(find.text('Search participants'))).length.equals(1);
    check(
      tester.widgetList(find.text('YOUR SESSION PARTICIPANTS')),
    ).length.equals(1);
    check(tester.widgetList(find.text('OTHER PARTICIPANTS'))).length.equals(1);
    check(tester.widgetList(find.text('Emily'))).length.equals(1);
  });

  testWidgets(
    'tapping a new-message person replaces the picker with its thread',
    (tester) async {
      final router = GoRouter(
        initialLocation: RouteNames.newMessage,
        routes: [
          GoRoute(
            path: RouteNames.newMessage,
            builder: (_, _) => const NewMessageScreen(),
          ),
          GoRoute(
            path: RouteNames.messageThread(':conversationId'),
            builder: (context, state) => Text(
              state.pathParameters['conversationId']!,
              textDirection: TextDirection.ltr,
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isCurrentMessagingUserKeeperProvider.overrideWith((ref) => false),
          ],
          child: MaterialApp.router(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            routerConfig: router,
          ),
        ),
      );
      await tester.tap(find.text('Vanessa'));
      await tester.pumpAndSettle();

      check(
        router.routeInformationProvider.value.uri.path,
      ).equals(RouteNames.messageThread('conv_1'));
      check(tester.widgetList(find.text('conv_1'))).length.equals(1);
    },
  );
}
