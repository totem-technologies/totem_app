import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leak_tracker_flutter_testing/leak_tracker_flutter_testing.dart';
import 'package:material_ui/material_ui.dart';

import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/features/sessions/controllers/features/session_messaging_controller.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';
import 'package:totem_core/features/sessions/widgets/action_bar/action_bar_chat_button.dart';
import 'package:totem_test_support/fake_auth_controller.dart';

import '../../../setup.dart';
import '../controllers/core/session_controller_mock.dart';
import '../transport/fake_session_transport.dart';

void main() {
  setUpAll(setupAppConfig);

  testWidgets(
    'chat provider retains incoming updates across rebuilds and safely detaches',
    (tester) async {
      final transport = FakeSessionTransport()
        ..localIdentity = 'participant'
        ..connectionState = SessionTransportConnectionState.connected;
      final fixture = FakeSessionControllerFixture()..mockTransport = transport;
      final session = FakeSessionController(fixture: fixture);
      fixture.chat.receive(_packet('prior'));
      late StateSetter rebuildConsumer;
      late void Function(SessionTransportPacket) deliver;
      var deliverDuringBuild = false;

      Widget consumer() => ProviderScope(
        overrides: [
          currentSessionProvider.overrideWith((ref) => session),
          currentSessionStateProvider.overrideWithValue(fixture.mockState),
          sessionScopeProvider.overrideWithValue(testSessionOptions),
          authControllerProvider.overrideWith(
            () => FakeAuthController(AuthState.unauthenticated()),
          ),
          isCurrentUserKeeperProvider.overrideWith((ref) => false),
          currentSessionEventProvider.overrideWith((ref) => null),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                rebuildConsumer = setState;
                return Consumer(
                  builder: (context, ref, _) {
                    if (deliverDuringBuild) {
                      deliverDuringBuild = false;
                      deliver(_packet('during-build'));
                    }
                    final current = ref.watch(sessionMessagesProvider);
                    final unread = ref.watch(sessionChatUnreadThreadsProvider);
                    return Column(
                      children: [
                        Text(
                          current.map((message) => message.message).join(', '),
                        ),
                        Text('unread: ${unread.contains(null)}'),
                        const ActionBarChatButton(),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpWidget(consumer());
      await tester.pump();
      await tester.pump();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(Consumer)),
        listen: false,
      );
      deliver = (packet) => container
          .read(sessionMessagingControllerProvider(session).notifier)
          .handleDataReceived(packet);
      deliverDuringBuild = true;
      rebuildConsumer(() {});
      await tester.pump();
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('prior, during-build'), findsOneWidget);

      // Both packets arrive before the next frame, so the stream projection
      // must retain the complete batch rather than only its last snapshot.
      deliver(_packet('one'));
      deliver(_packet('two'));
      await tester.pump();
      await tester.pump();
      expect(find.text('prior, during-build, one, two'), findsOneWidget);
      expect(find.text('unread: true'), findsOneWidget);
      expect(find.text('New message from Keeper'), findsOneWidget);

      deliver(
        _packet(
          'unsend',
          topic: SessionCommunicationTopics.chatUnsend.topic,
          body: {
            'sessionSlug': fixture.mockState.roomState.sessionSlug,
            'id': 'one',
          },
        ),
      );
      await tester.pump();
      expect(fixture.chat.messages.map((message) => message.id), [
        'prior',
        'during-build',
        'two',
      ]);
      await tester.pump();
      expect(find.text('unread: true'), findsOneWidget);

      // Queue an incoming update and detach the real consumer before the
      // stream's pending presentation callback can run.
      deliver(_packet('three'));
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      await transport.dispose();
    },
    // auto_size_text 3.0.0 leaks its temporary TextPainters while fitting text.
    // Keep all other leak checks active for this test.
    experimentalLeakTesting: LeakTesting.settings.withIgnored(
      classes: <String>['TextPainter'],
    ),
  );
}

SessionTransportPacket _packet(
  String id, {
  String topic = 'lk-chat-topic',
  Map<String, Object?>? body,
}) => SessionTransportPacket(
  topic: topic,
  senderIdentity: 'keeper-1',
  bytes: utf8.encode(
    jsonEncode(body ?? {'id': id, 'message': id, 'timestamp': 1}),
  ),
);
