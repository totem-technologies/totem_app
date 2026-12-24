import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

class FakeMessagesRepository implements MessagesRepository {
  Future<MessagePageSchema> Function(String conversationId, int page)? onRead;
  Future<ConversationSummarySchema> Function(String conversationId)?
  onConversation;
  Future<MessageSchema> Function(
    String conversationId,
    String text,
    String? clientMessageId,
  )?
  onSend;
  Future<MessageSchema> Function(
    String conversationId,
    String messageId,
    String text,
  )?
  onEdit;
  Future<MessageSchema> Function(String conversationId, String messageId)?
  onDelete;
  Future<void> Function(String conversationId)? onMarkAsRead;
  final sent =
      <
        ({
          String conversationId,
          String text,
          String? clientMessageId,
          String? sessionSlug,
        })
      >[];
  final edited = <String>[];
  final deleted = <String>[];
  int reads = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<ConversationSummarySchema> getConversation(
    String conversationId,
  ) async =>
      await onConversation?.call(conversationId) ??
      ConversationSummarySchema(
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
        canSend: true,
      );

  @override
  Future<BulkMessageResponseSchema> sendBulkMessage(
    String sessionSlug,
    String text,
    Map<String, String> clientMessageIds,
  ) => throw UnimplementedError();

  @override
  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    reads++;
    return await onRead?.call(conversationId, page) ??
        const MessagePageSchema(count: 0, items: []);
  }

  @override
  Future<MessageSchema> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async {
    sent.add((
      conversationId: conversationId,
      text: text,
      clientMessageId: clientMessageId,
      sessionSlug: sessionSlug,
    ));
    return await onSend?.call(conversationId, text, clientMessageId) ??
        MessageSchema(
          id: 'sent-${clientMessageId ?? text}',
          conversationId: conversationId,
          senderId: 'me',
          text: text,
          clientMessageId: clientMessageId ?? text,
          sentAt: DateTime(2024),
        );
  }

  @override
  Future<MessageSchema> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async {
    edited.add('$messageId:$text');
    return await onEdit?.call(conversationId, messageId, text) ??
        MessageSchema(
          id: messageId,
          clientMessageId: messageId,
          conversationId: conversationId,
          senderId: 'me',
          text: text,
          sentAt: DateTime(2024),
        );
  }

  @override
  Future<MessageSchema> deleteMessage(
    String conversationId,
    String messageId,
  ) async {
    deleted.add(messageId);
    return await onDelete?.call(conversationId, messageId) ??
        MessageSchema(
          id: messageId,
          clientMessageId: messageId,
          conversationId: conversationId,
          senderId: 'me',
          text: null,
          sentAt: DateTime(2024),
          deletedAt: Omittable(DateTime(2024)),
        );
  }

  @override
  Future<void> markAsRead(String conversationId) async =>
      await onMarkAsRead?.call(conversationId);
}
