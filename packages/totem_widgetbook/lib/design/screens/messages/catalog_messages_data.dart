// Sample conversations for the Messages tab stories, copied from the
// app's stub messages repository with fixed message ids.
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

export 'package:totem_core/features/messages/repositories/messages_repository.dart'
    show messagesRepositoryProvider;

class CatalogInboxNotifier extends InboxUnread {
  CatalogInboxNotifier(this.empty);

  final bool empty;

  @override
  InboxState build(String accountSlug) => InboxState(
    items: catalogInbox(empty: empty),
    count: empty ? 0 : catalogInbox(empty: empty).length,
    page: 1,
  );
}

/// The conversation the thread and split view stories open (Vanessa).
const catalogConversationId = 'conv_1';

PublicUserSchema _peer(String name, String slug) => PublicUserSchema(
  profileAvatarType: ProfileAvatarTypeEnum.td,
  dateCreated: DateTime.utc(2026),
  name: Omittable(name),
  slug: Omittable(slug),
  profileAvatarSeed: '$slug-seed',
);

MessageSchema _message(
  String id,
  String conversationId,
  String text, {
  required Duration ago,
  required bool isOwn,
}) => MessageSchema(
  id: id,
  conversationId: conversationId,
  senderId: isOwn ? 'me' : conversationId,
  text: text,
  sentAt: DateTime.now().subtract(ago),
  clientMessageId: id,
);

ConversationSummarySchema _conversation(String id) {
  final (peer, messages, unread) = catalogConversations[id]!;
  return ConversationSummarySchema(
    id: id,
    peer: PeerSchema(
      name: peer.name.value ?? 'Unknown',
      slug: peer.slug.value ?? id,
      profileAvatarSeed: peer.profileAvatarSeed,
      profileImage: null,
    ),
    lastMessage: null,
    latestActivityAt: messages.first.sentAt,
    historyUpdatedAt: messages.first.sentAt,
    isUnread: unread > 0,
    canSend: true,
  );
}

/// The stub repository's conversations, with fixed ids so the thread story
/// can open one.
final catalogConversations = <String, (PublicUserSchema, List<MessageSchema>, int)>{
  'conv_1': (
    _peer('Vanessa', 'vanessa'),
    [
      _message(
        'm1-6',
        'conv_1',
        'That really means a lot to me, thank you for sharing',
        ago: const Duration(minutes: 1),
        isOwn: false,
      ),
      _message(
        'm1-5',
        'conv_1',
        "I hear you. I've been there so many times. You're not alone, I promise.",
        ago: const Duration(minutes: 2),
        isOwn: false,
      ),
      _message(
        'm1-4',
        'conv_1',
        "Honestly, today's been tough. But talking helps. It's nice not to feel alone in it.",
        ago: const Duration(minutes: 4),
        isOwn: true,
      ),
      _message(
        'm1-3',
        'conv_1',
        'Totally. Some days are harder than others. How are you doing today?',
        ago: const Duration(minutes: 7),
        isOwn: false,
      ),
      _message(
        'm1-2',
        'conv_1',
        "Hi Vanessa! Thanks for reaching out. It's nice to connect with someone who gets it.",
        ago: const Duration(minutes: 10),
        isOwn: true,
      ),
      _message(
        'm1-1',
        'conv_1',
        'Hey! I saw your profile and I think we have a lot in common.',
        ago: const Duration(minutes: 12),
        isOwn: false,
      ),
    ],
    2,
  ),
  'conv_2': (
    _peer('Marcus', 'marcus'),
    [
      _message(
        'm2-1',
        'conv_2',
        "I'll check in with you tomorrow",
        ago: const Duration(hours: 1),
        isOwn: true,
      ),
    ],
    0,
  ),
  'conv_3': (
    _peer('Sarah', 'sarah'),
    [
      _message(
        'm3-1',
        'conv_3',
        'Take care of yourself this weekend',
        ago: const Duration(days: 1),
        isOwn: true,
      ),
    ],
    0,
  ),
  'conv_4': (
    _peer('Jordan', 'jordan'),
    [
      _message(
        'm4-1',
        'conv_4',
        '3 months sober today! Wanted to share...',
        ago: const Duration(days: 2),
        isOwn: false,
      ),
    ],
    0,
  ),
  'conv_5': (
    _peer('Alex', 'alex'),
    [
      _message(
        'm5-1',
        'conv_5',
        'Let me know if you ever want to talk again',
        ago: const Duration(days: 3),
        isOwn: false,
      ),
    ],
    0,
  ),
};

/// Serves the catalog conversations with fixed message ids.
class CatalogMessagesRepository implements MessagesRepository {
  CatalogMessagesRepository({required this.empty});

  final bool empty;

  @override
  Future<ConversationPageSchema> getInbox({
    int page = 1,
    int perPage = 50,
  }) async {
    final items = empty
        ? <ConversationSummarySchema>[]
        : [for (final id in catalogConversations.keys) _conversation(id)];
    return ConversationPageSchema(
      count: items.length,
      items: items,
      totalUnreadCount: items.where((item) => item.isUnread).length,
    );
  }

  /// Each thread fits on one page, so there are no older messages.
  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => MessagePageSchema(
    count: catalogConversations[conversationId]?.$2.length ?? 0,
    items: page == 1
        ? catalogConversations[conversationId]?.$2 ?? const []
        : const [],
  );

  @override
  Future<ConversationSummarySchema> getConversation(
    String conversationId,
  ) async {
    if (empty || !catalogConversations.containsKey(conversationId)) {
      throw StateError('Conversation not found: $conversationId');
    }
    return _conversation(conversationId);
  }

  @override
  Future<ConversationSummarySchema> openConversation(String recipientSlug) =>
      throw UnimplementedError();

  @override
  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<PagedSessionParticipantSchema> getSessionParticipants(
    String sessionSlug, {
    String? search,
    int limit = 50,
    int offset = 0,
  }) => throw UnimplementedError();

  @override
  Future<BulkMessageResponseSchema> sendBulkMessage(
    String sessionSlug,
    String text,
    Map<String, String> clientMessageIds,
  ) => throw UnimplementedError();

  @override
  Future<MessageSchema> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async =>
      _message('sent', conversationId, text, ago: Duration.zero, isOwn: true);

  @override
  Future<MessageSchema> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) => throw UnimplementedError();

  @override
  Future<MessageSchema> deleteMessage(
    String conversationId,
    String messageId,
  ) => throw UnimplementedError();

  @override
  Future<void> markAsRead(String conversationId) async {}
}

/// Catalog inbox data using the same summary contract as the server.
List<ConversationSummarySchema> catalogInbox({required bool empty}) => empty
    ? const []
    : [for (final id in catalogConversations.keys) _conversation(id)];

/// The [catalogConversationId] conversation as the inbox lists it.
ConversationSummarySchema get catalogOpenConversation =>
    _conversation(catalogConversationId);
