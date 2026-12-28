import 'dart:async';

import 'package:checks/checks.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/config/theme.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';
import 'package:totem_core/core/services/secure_storage.dart';
import 'package:totem_core/features/messages/message_cache.dart';
import 'package:totem_core/features/messages/providers/thread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:totem_core/features/messages/widgets/message_action_menu.dart';
import 'package:totem_core/features/messages/widgets/private_thread_content.dart';
import 'package:totem_core/features/sessions/widgets/background.dart';
import 'package:totem_core/shared/widgets/chat/message_bubble.dart';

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
    'selected bubble text keeps secondary click from opening actions',
    (tester) async {
      var actionsOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MessageBubble(
              text: 'Select this message',
              timestamp: 'now',
              isOwn: true,
              onSecondaryTap: () => actionsOpened = true,
            ),
          ),
        ),
      );
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));

      await tester.longPress(find.text('Select this message'));
      await tester.pump();
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryButton,
      );
      addTearDown(mouse.removePointer);
      await mouse.down(tester.getCenter(find.text('Select this message')));
      await mouse.up();
      await tester.pump();

      check(actionsOpened).isFalse();
    },
  );

  testWidgets('short message actions open beside their action button', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageActionMenu(
            onEdit: () {},
            builder: (action, openMenu, isOpen) => MessageBubble(
              text: 'Hi',
              timestamp: 'now',
              isOwn: true,
              action: action,
              actionOpen: isOpen,
              onLongPress: openMenu,
              onSecondaryTap: openMenu,
            ),
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));

    await tester.longPress(find.text('Hi'));
    await tester.pumpAndSettle();
    final trigger = tester.getRect(find.byTooltip('More message actions'));
    final menuItem = tester.getRect(find.byType(MenuItemButton));
    check(menuItem.top).isCloseTo(trigger.bottom, 12);
  });

  testWidgets('message actions expire while the menu is open', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MessageActionMenu(
            expiresAt: DateTime.now().add(const Duration(seconds: 2)),
            onEdit: () {},
            builder: (action, _, _) => action,
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));

    await tester.tap(find.byTooltip('More message actions'));
    await tester.pumpAndSettle();
    check(find.text('Edit message').evaluate().length).equals(1);

    await tester.pump(const Duration(seconds: 2));
    check(find.text('Edit message').evaluate().length).equals(0);
  });

  testWidgets(
    'failed send retains one pending message and preserves new drafts',
    (tester) async {
      final sendGate = Completer<void>();
      final sendFailures = <Exception>[
        AppDataException('Rate limited', code: 'HTTP_ERROR_429'),
      ];
      final repository = FakeMessagesRepository()
        ..onRead = (conversationId, _) async {
          return MessagePageSchema(
            count: 1,
            items: [
              MessageSchema(
                id: 'history-message',
                clientMessageId: 'history-message',
                conversationId: conversationId,
                senderId: 'peer',
                text: 'Loaded history',
                sentAt: DateTime(2024),
              ),
            ],
          );
        }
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
            messageCacheProvider.overrideWithValue(
              MessageCache(SecureStorage(), enabled: false),
            ),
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
      check(find.text('Loaded history').evaluate().length).equals(1);
      check(find.text('Sending…').evaluate().length).equals(0);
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
      check(find.text('Loaded history').evaluate().length).equals(1);
      check(find.text('Sending…').evaluate().length).equals(0);
      check(tester.widgetList(find.text('Retry')).length).equals(1);

      await tester.pump(const Duration(seconds: 5));

      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump();

      check(
        repository.sent.map((message) => message.text).toList(),
      ).deepEquals(['hello', 'hello']);
      check(
        repository.sent.last.clientMessageId,
      ).equals(repository.sent.first.clientMessageId);
      check(tester.widgetList(find.text('hello')).length).equals(1);
      check(find.text('Loaded history').evaluate().length).equals(1);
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
            messageCacheProvider.overrideWithValue(
              MessageCache(SecureStorage(), enabled: false),
            ),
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

      check(tester.widgetList(find.text('Retry')).length).equals(1);
    },
  );

  testWidgets('permanent send failures preserve the composer draft', (
    tester,
  ) async {
    final repository = FakeMessagesRepository()
      ..onSend = (_, _, _) async {
        throw AppDataException('Invalid message', code: 'HTTP_ERROR_422');
      };

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(
            MessageCache(SecureStorage(), enabled: false),
          ),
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

    check(
      tester.widget<TextFormField>(find.byType(TextFormField)).controller!.text,
    ).equals('invalid');
    check(tester.widgetList(find.text('Retry')).length).equals(0);
    check(tester.widgetList(find.text('Edit')).length).equals(0);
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
              sentAt: DateTime.now(),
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
        messageCacheProvider.overrideWithValue(
          MessageCache(SecureStorage(), enabled: false),
        ),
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

  testWidgets('incoming and deleted messages preserve the composer draft', (
    tester,
  ) async {
    var historyUpdatedAt = DateTime(2024);
    var messages = <MessageSchema>[
      MessageSchema(
        id: 'own-message',
        clientMessageId: 'own-message',
        conversationId: 'conversation',
        senderId: 'me',
        text: 'Earlier message',
        sentAt: DateTime.now(),
      ),
    ];
    final repository = FakeMessagesRepository()
      ..onRead = (_, _) async {
        return MessagePageSchema(count: messages.length, items: messages);
      }
      ..onConversation = (conversationId) async => ConversationSummarySchema(
        id: conversationId,
        peer: const PeerSchema(
          name: 'Peer',
          slug: 'peer',
          profileAvatarSeed: null,
          profileImage: null,
        ),
        lastMessage: null,
        latestActivityAt: null,
        historyUpdatedAt: historyUpdatedAt,
        isUnread: false,
        canSend: true,
      );
    final draftController = TextEditingController();
    addTearDown(draftController.dispose);
    final container = ProviderContainer(
      overrides: [
        authControllerProvider.overrideWith(_AuthController.new),
        messagesRepositoryProvider.overrideWithValue(repository),
        messageCacheProvider.overrideWithValue(
          MessageCache(SecureStorage(), enabled: false),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(threadProvider('conversation').future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: PrivateThreadContent(
              conversationId: 'conversation',
              canSend: true,
              draftController: draftController,
            ),
          ),
        ),
      ),
    );
    addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.byType(TextFormField), 'keep this draft');
    historyUpdatedAt = DateTime(2024, 1, 2);
    messages = [
      ...messages,
      MessageSchema(
        id: 'incoming-message',
        clientMessageId: 'incoming-message',
        conversationId: 'conversation',
        senderId: 'peer',
        text: 'Incoming message',
        sentAt: DateTime(2024, 1, 2),
      ),
    ];
    await container.read(threadProvider('conversation').notifier).refresh();
    await tester.pump();

    check(find.text('Incoming message').evaluate().length).equals(1);
    check(draftController.text).equals('keep this draft');

    await container
        .read(threadProvider('conversation').notifier)
        .delete('own-message');
    await tester.pump();

    check(find.text('Message deleted').evaluate().length).equals(1);
    check(draftController.text).equals('keep this draft');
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
              sentAt: DateTime.now(),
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
      }
      ..onEdit = (_, messageId, text) async => MessageSchema(
        id: messageId,
        clientMessageId: messageId,
        conversationId: 'conversation',
        senderId: 'me',
        text: text,
        sentAt: DateTime.now(),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_AuthController.new),
          messagesRepositoryProvider.overrideWithValue(repository),
          messageCacheProvider.overrideWithValue(
            MessageCache(SecureStorage(), enabled: false),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: RoomBackground(
              status: RoomStatus.waitingRoom,
              child: PrivateThreadContent(
                conversationId: 'conversation',
                canSend: false,
              ),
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
    final mouse = await tester.createGesture(
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryButton,
    );
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(history));
    await tester.pump();
    final menuAnchor = find.ancestor(
      of: find.byTooltip('More message actions').first,
      matching: find.byType(MenuAnchor),
    );
    check(
      tester.widget<MenuAnchor>(menuAnchor).style!.backgroundColor!.resolve({}),
    ).equals(AppTheme.surfaceCard);

    await mouse.down(tester.getCenter(history));
    await mouse.up();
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
    check(find.text('(edited)').evaluate().length).equals(0);
  });
}
