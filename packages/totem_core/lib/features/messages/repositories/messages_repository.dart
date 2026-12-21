import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/core/services/api_service.dart';
import 'package:totem_core/core/services/repository_utils.dart';
import 'package:totem_core/features/messages/models/conversation.dart';
import 'package:totem_core/features/messages/models/message.dart';
import 'package:uuid/uuid.dart';

part 'messages_repository.g.dart';

abstract class MessagesRepository {
  Future<List<Conversation>> getConversations({int page = 1, int perPage = 50});

  Future<ConversationPageSchema> getInbox({int page = 1, int perPage = 50});

  Future<ConversationSummarySchema> openConversation(String recipientSlug);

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

  Future<List<Message>> getMessages(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  });

  Future<({List<Message> messages, int count})> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    final messages = await getMessages(
      conversationId,
      page: page,
      perPage: perPage,
    );
    return (messages: messages, count: messages.length);
  }

  Future<Message> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  });

  Future<Message> editMessage(
    String conversationId,
    String messageId,
    String text,
  );

  Future<Message> deleteMessage(String conversationId, String messageId);

  Future<void> markAsRead(String conversationId);
}

class ApiMessagesRepository implements MessagesRepository {
  ApiMessagesRepository(this._api, {required this.currentUserSlug});

  final ClientApi _api;
  final String? Function() currentUserSlug;

  @override
  Future<List<Conversation>> getConversations({
    int page = 1,
    int perPage = 50,
  }) async {
    final response = await RepositoryUtils.handleApiCall(
      apiCall: () =>
          _api.messages.messagesConversations(page: page, perPage: perPage),
      operationName: 'load conversations',
    );
    final userSlug = currentUserSlug();
    return response.items
        .map((item) => Conversation.fromApi(item, currentUserSlug: userSlug))
        .toList();
  }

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
  Future<List<Message>> getMessages(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async => (await getMessagePage(
    conversationId,
    page: page,
    perPage: perPage,
  )).messages;

  @override
  Future<({List<Message> messages, int count})> getMessagePage(
    String conversationId, {
    int page = 1,
    int perPage = 50,
  }) async {
    final response = await RepositoryUtils.handleApiCall(
      apiCall: () => _api.messages.messagesHistory(
        conversationId: conversationId,
        page: page,
        perPage: perPage,
      ),
      operationName: 'load message history',
    );
    final userSlug = currentUserSlug();
    return (
      messages: response.items
          .map((item) => Message.fromApi(item, currentUserSlug: userSlug))
          .toList(),
      count: response.count,
    );
  }

  @override
  Future<Message> sendMessage(
    String conversationId,
    String text, {
    String? clientMessageId,
    String? sessionSlug,
  }) async {
    final response = await RepositoryUtils.handleApiCall(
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
    return Message.fromApi(response, currentUserSlug: currentUserSlug());
  }

  @override
  Future<Message> editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async {
    final response = await RepositoryUtils.handleApiCall<MessageSchema>(
      apiCall: () => _api.messages.messagesEdit(
        conversationId: conversationId,
        messageId: messageId,
        body: EditMessageSchema(text: text),
      ),
      operationName: 'edit message',
    );
    return Message.fromApi(response, currentUserSlug: currentUserSlug());
  }

  @override
  Future<Message> deleteMessage(String conversationId, String messageId) async {
    final response = await RepositoryUtils.handleApiCall<MessageSchema>(
      apiCall: () => _api.messages.messagesDelete(
        conversationId: conversationId,
        messageId: messageId,
      ),
      operationName: 'delete message',
    );
    return Message.fromApi(response, currentUserSlug: currentUserSlug());
  }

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
  return ApiMessagesRepository(
    ref.watch(apiServiceProvider),
    currentUserSlug: () => ref.read(authControllerProvider).user?.slug.value,
  );
}
