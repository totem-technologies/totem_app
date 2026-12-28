import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/repository_utils.dart';

import 'package:uuid/uuid.dart';

part 'messages_repository.g.dart';

abstract class MessagesRepository {
  Future<ConversationPageSchema> getInbox({int page = 1, int perPage = 50});

  Future<ConversationSummarySchema> openConversation(String recipientSlug);

  Future<ConversationSummarySchema> getConversation(String conversationId);

  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  });

  Future<PagedSessionParticipantSchema> getSessionParticipants(
    String sessionSlug, {
    String? search,
    int limit = 50,
    int offset = 0,
  });

  Future<BulkMessageResponseSchema> sendBulkMessage(
    String sessionSlug,
    String text,
    Map<String, String> clientMessageIds,
  );

  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  });

  Future<MessageSchema> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  });

  Future<MessageSchema> editMessage(
    String conversationId,
    String messageId,
    String text,
  );

  Future<MessageSchema> deleteMessage(String conversationId, String messageId);

  Future<void> markAsRead(String conversationId);
}

class ApiMessagesRepository implements MessagesRepository {
  ApiMessagesRepository(this._api);

  final ClientApi _api;

  @override
  Future<ConversationPageSchema> getInbox({int page = 1, int perPage = 50}) =>
      RepositoryUtils.handleApiCall(
        apiCall: () =>
            _api.messages.messagesConversations(page: page, perPage: perPage),
        operationName: 'load inbox',
      );

  @override
  Future<ConversationSummarySchema> openConversation(String recipientSlug) =>
      RepositoryUtils.handleApiCall(
        apiCall: () => _api.messages.messagesConversationCreate(
          body: ConversationCreateSchema(recipientSlug: recipientSlug),
        ),
        operationName: 'open conversation',
      );

  @override
  Future<ConversationSummarySchema> getConversation(String conversationId) =>
      RepositoryUtils.handleApiCall(
        apiCall: () => _api.messages.messagesConversationDetail(
          conversationId: conversationId,
        ),
        operationName: 'load conversation',
      );

  @override
  Future<PagedRecipientSchema> getRecipients({
    String? search,
    int limit = 50,
    int offset = 0,
  }) => RepositoryUtils.handleApiCall(
    apiCall: () => _api.messages.messagesRecipients(
      search: search,
      limit: limit,
      offset: offset,
    ),
    operationName: 'load message recipients',
  );

  @override
  Future<PagedSessionParticipantSchema> getSessionParticipants(
    String sessionSlug, {
    String? search,
    int limit = 50,
    int offset = 0,
  }) => RepositoryUtils.handleApiCall(
    apiCall: () => _api.messages.messagesSessionParticipants(
      sessionSlug: sessionSlug,
      search: search,
      limit: limit,
      offset: offset,
    ),
    operationName: 'load session participants',
  );

  @override
  Future<BulkMessageResponseSchema> sendBulkMessage(
    String sessionSlug,
    String text,
    Map<String, String> clientMessageIds,
  ) => RepositoryUtils.handleApiCall(
    apiCall: () => _api.messages.messagesBulk(
      sessionSlug: sessionSlug,
      body: BulkSendMessageSchema(
        text: text,
        recipients: [
          for (final entry in clientMessageIds.entries)
            BulkMessageRecipientSchema(
              recipientSlug: entry.key,
              clientMessageId: entry.value,
            ),
        ],
      ),
    ),
    operationName: 'send bulk message',
  );

  @override
  Future<MessagePageSchema> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) => RepositoryUtils.handleApiCall(
    apiCall: () => _api.messages.messagesHistory(
      conversationId: conversationId,
      page: page,
      perPage: perPage,
    ),
    operationName: 'load message history',
  );

  @override
  Future<MessageSchema> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) => RepositoryUtils.handleApiCall(
    apiCall: () => _api.messages.messagesSend(
      conversationId: conversationId,
      body: SendMessageSchema(
        text: text,
        clientMessageId: clientMessageId ?? const Uuid().v4(),
        sessionSlug: sessionSlug == null
            ? const Omittable.absent()
            : Omittable(sessionSlug),
      ),
    ),
    operationName: 'send message',
  );

  @override
  Future<MessageSchema> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) => RepositoryUtils.handleApiCall<MessageSchema>(
    apiCall: () => _api.messages.messagesEdit(
      conversationId: conversationId,
      messageId: messageId,
      body: EditMessageSchema(text: text),
    ),
    operationName: 'edit message',
  );

  @override
  Future<MessageSchema> deleteMessage(
    String conversationId,
    String messageId,
  ) => RepositoryUtils.handleApiCall<MessageSchema>(
    apiCall: () => _api.messages.messagesDelete(
      conversationId: conversationId,
      messageId: messageId,
    ),
    operationName: 'delete message',
  );

  @override
  Future<void> markAsRead(String conversationId) async {
    await RepositoryUtils.handleApiCall(
      apiCall: () => _api.messages.messagesRead(conversationId: conversationId),
      operationName: 'mark conversation as read',
    );
  }
}

@riverpod
MessagesRepository messagesRepository(Ref ref) {
  ref.watch(authControllerProvider);
  return ApiMessagesRepository(ref.watch(apiServiceProvider));
}
