import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';

import '../messages_repository_fake.dart';

class _AuthController extends AuthController {
  @override
  AuthState build() => AuthState.authenticated(
    user: UserSchema(
      isMessagingKeeper: false,
      profileAvatarType: ProfileAvatarTypeEnum.td,
      circleCount: 0,
      email: 'me@example.com',
      dateCreated: DateTime(2024),
      slug: const Omittable('me'),
    ),
  );

  @override
  bool get isAuthenticated => true;
  @override
  UserSchema? get user => state.user;
  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();
  @override
  Future<void> checkExistingAuth() async {}
  @override
  Future<void> deleteAccount() async {}
  @override
  Future<void> logout() async {}
}

void main() {
  testWidgets(
    'failed send retains one pending message and preserves new drafts',
    (tester) async {
      final sendGate = Completer<void>();
      final sendFailures = <Exception>[
        AppDataException('Rate limited', code: 'HTTP_ERROR_429'),
      ];
      final repository = FakeMessagesRepository()
        ..onSend = (conversationId, text, clientMessageId) async {
          await sendGate.future;
          if (sendFailures.isNotEmpty) throw sendFailures.removeAt(0);
          return MessageSchema(
            id: 'sent',
            conversationId: conversationId,
            senderId: 'me',
            text: text,
            clientMessageId: clientMessageId ?? text,
            sentAt: DateTime(2024),
          );
        };
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_AuthController.new),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: PrivateThreadContent(
                conversationId: 'conversation',
                canSend: true,
              ),
            ),
          ),
        ),
      );
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
      });
      await tester.pump();
      await tester.pump();

      await tester.enterText(find.byType(TextFormField), 'hello');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pump();

      check(
        repository.sent.map((message) => message.text).toList(),
      ).deepEquals(['hello']);
      check(tester.widgetList(find.text('Sending…')).length).equals(1);
      check(tester.widgetList(find.text('Retry')).length).equals(0);

      await tester.enterText(find.byType(TextFormField), 'next draft');
      sendGate.complete();
      await tester.pump();
      await tester.pump();
      check(
        tester
            .widget<TextFormField>(find.byType(TextFormField))
            .controller!
            .text,
      ).equals('next draft');
      check(tester.widgetList(find.text('hello')).length).equals(1);
      check(tester.widgetList(find.text('Sending…')).length).equals(0);
      check(tester.widgetList(find.text('Retry')).length).equals(1);
      check(
        find
            .text('You are sending messages too quickly. Try again shortly.')
            .evaluate()
            .length,
      ).equals(1);
      await tester.pump(const Duration(seconds: 5));

      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();

      check(
        repository.sent.map((message) => message.text).toList(),
      ).deepEquals(['hello', 'hello']);
      check(tester.widgetList(find.text('hello')).length).equals(1);
      check(tester.widgetList(find.text('Retry')).length).equals(0);
    },
  );

  testWidgets(
    'service unavailable feedback keeps a transient retry available',
    (tester) async {
      final repository = FakeMessagesRepository()
        ..onSend = (_, _, _) async {
          throw AppDataException('Unavailable', code: 'HTTP_ERROR_503');
        };
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(_AuthController.new),
            messagesRepositoryProvider.overrideWithValue(repository),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: PrivateThreadContent(
                conversationId: 'conversation',
                canSend: true,
              ),
            ),
          ),
        ),
      );
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      await tester.pump();
      await tester.pump();

      await tester.enterText(find.byType(TextFormField), 'hello');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('message-input-send')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      check(
        find
            .text(
              'Messaging is temporarily unavailable. Please try again later.',
            )
            .evaluate()
            .length,
      ).equals(1);
      check(tester.widgetList(find.text('Retry')).length).equals(1);
    },
  );

  testWidgets('permanent send failures can be corrected at the rune limit', (
    tester,
  ) async {
    final correctedText = List.filled(4000, '😀').join();
    var invalidResponsesRemaining = 2;
    final repository = FakeMessagesRepository()
      ..onSend = (conversationId, text, clientMessageId) async {
        if (invalidResponsesRemaining > 0) {
          invalidResponsesRemaining--;
          throw AppDataException('Invalid message', code: 'HTTP_ERROR_422');
        }
        return MessageSchema(
          id: 'sent',
          conversationId: conversationId,
          senderId: 'me',
          text: text,
          clientMessageId: clientMessageId ?? text,
          sentAt: DateTime(2024),
        );
      };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: PrivateThreadContent(
              conversationId: 'conversation',
              canSend: true,
            ),
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.byType(TextFormField), 'invalid');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('message-input-send')));
    await tester.pumpAndSettle();
    check(tester.widgetList(find.text('Retry')).length).equals(0);
    check(
      find
          .text(
            'This message cannot be sent as written. Edit it or discard it.',
          )
          .evaluate()
          .length,
    ).equals(1);
    check(tester.widgetList(find.text('Edit')).length).equals(1);
    check(tester.widgetList(find.text('Discard')).length).equals(1);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final correctionField = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(correctionField, '   ');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pump();
    check(find.byType(AlertDialog).evaluate().length).equals(1);

    await tester.enterText(correctionField, 'still invalid');
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pump();
    await tester.pump();
    check(find.text('invalid').evaluate().length).equals(1);
    check(tester.widgetList(find.text('Edit')).length).equals(1);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      correctedText,
    );
    await tester.pump();
    await tester.tap(find.text('Send'));
    await tester.pump();
    await tester.pump();

    check(
      repository.sent.map((message) => message.text).toList(),
    ).deepEquals(['invalid', 'still invalid', correctedText]);
    check(find.text('invalid').evaluate().length).equals(0);
    check(tester.widgetList(find.text('Edit')).length).equals(0);
  });

  testWidgets('permanent send failures can be discarded', (tester) async {
    final repository = FakeMessagesRepository()
      ..onSend = (_, _, _) async {
        throw AppDataException('Invalid message', code: 'HTTP_ERROR_422');
      };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: PrivateThreadContent(
              conversationId: 'conversation',
              canSend: true,
            ),
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.byType(TextFormField), 'invalid');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('message-input-send')));
    await tester.pumpAndSettle();
    check(find.text('invalid').evaluate().length).equals(1);
    check(tester.widgetList(find.text('Retry')).length).equals(0);

    await tester.tap(find.text('Discard'));
    await tester.pump();
    check(find.text('invalid').evaluate().length).equals(0);
    check(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
    ).equals('');
    check(tester.widgetList(find.text('Discard')).length).equals(0);
  });

  testWidgets('mutation revalidation can enable composer sending', (
    tester,
  ) async {
    var canSend = false;
    final repository = FakeMessagesRepository()
      ..onConversation = (conversationId) async {
        return ConversationSummarySchema(
          id: conversationId,
          peer: const PeerSchema(
            name: 'Peer',
            slug: 'peer',
            profileAvatarSeed: null,
            profileImage: null,
          ),
          lastMessage: null,
          latestActivityAt: null,
          historyUpdatedAt: DateTime(2024),
          isUnread: false,
          canSend: canSend,
        );
      }
      ..onRead = (conversationId, _) async {
        return MessagePageSchema(
          count: 1,
          items: [
            MessageSchema(
              id: 'own-message',
              clientMessageId: 'own-message',
              conversationId: conversationId,
              senderId: 'me',
              text: 'Earlier message',
              sentAt: DateTime(2024),
            ),
          ],
        );
      }
      ..onEdit = (_, _, _) async {
        canSend = true;
        throw AppDataException('Message unavailable', code: 'HTTP_ERROR_404');
      };
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_AuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(container.dispose);
    await container.read(threadProvider('conversation').future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(
            body: PrivateThreadContent(
              conversationId: 'conversation',
              canSend: false,
            ),
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pump();
    await tester.pump();
    check(
      tester.widget<TextFormField>(find.byType(TextFormField)).enabled,
    ).equals(false);

    await check(
      container
          .read(threadProvider('conversation').notifier)
          .edit('own-message', 'Updated history'),
    ).throws<AppDataException>();
    await tester.pump();

    check(
      tester.widget<TextFormField>(find.byType(TextFormField)).enabled,
    ).equals(true);
  });

  testWidgets('read-only history keeps own edit and delete actions available', (
    tester,
  ) async {
    final repository = FakeMessagesRepository()
      ..onRead = (conversationId, _) async {
        return MessagePageSchema(
          count: 1,
          items: [
            MessageSchema(
              id: 'own-message',
              clientMessageId: 'own-message',
              conversationId: conversationId,
              senderId: 'me',
              text: 'Earlier message',
              sentAt: DateTime(2024),
            ),
          ],
        );
      }
      ..onConversation = (conversationId) async {
        return ConversationSummarySchema(
          id: conversationId,
          peer: const PeerSchema(
            name: 'Peer',
            slug: 'peer',
            profileAvatarSeed: null,
            profileImage: null,
          ),
          lastMessage: null,
          latestActivityAt: null,
          historyUpdatedAt: DateTime(2024),
          isUnread: false,
          canSend: false,
        );
      };
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: PrivateThreadContent(
              conversationId: 'conversation',
              canSend: false,
            ),
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pump();
    await tester.pump();

    check(find.text('Earlier message').evaluate().length).equals(1);
    check(
      tester.widget<TextFormField>(find.byType(TextFormField)).enabled,
    ).isFalse();

    final history = find.text('Earlier message');
    await tester.ensureVisible(history);
    await tester.tap(find.byTooltip('Message actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit message'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      ),
      'Updated history',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    check(repository.edited).deepEquals(['own-message:Updated history']);
    final updatedHistory = find.text('Updated history');
    check(updatedHistory.evaluate().length).equals(1);
    await tester.ensureVisible(updatedHistory);
    await tester.longPressAt(tester.getCenter(updatedHistory));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete message'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Delete'));
    await tester.pumpAndSettle();
    check(repository.deleted).deepEquals(['own-message']);
    check(find.text('Message deleted').evaluate().length).equals(1);
  });
}
