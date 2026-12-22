// GENERATED CODE - DO NOT MODIFY BY HAND

import 'dart:async';
import 'dart:convert';
import 'package:degenerate_runtime/degenerate_runtime.dart';
import '../models/bulk_message_response_schema.dart';
import '../models/bulk_send_message_schema.dart';
import '../models/conversation_create_schema.dart';
import '../models/conversation_page_schema.dart';
import '../models/conversation_summary_schema.dart';
import '../models/edit_message_schema.dart';
import '../models/everyone_message_request.dart';
import '../models/message_page_schema.dart';
import '../models/message_schema.dart';
import '../models/messaging_error_schema.dart';
import '../models/paged_recipient_schema.dart';
import '../models/paged_session_participant_schema.dart';
import '../models/read_state_schema.dart';
import '../models/room_error_response.dart';
import '../models/send_message_schema.dart';

/// MessagesApi operations.
///
/// All operations return [ApiResult] - use pattern matching to handle
/// success, error, and exception cases.
final class MessagesApi with ApiExecutor {
  const MessagesApi(this.apiConfig);

  @override
  final ApiConfig apiConfig;

  /// List Conversations
  ///
  /// `GET /api/mobile/protected/messages/conversations`
  Future<ApiResult<ConversationPageSchema, MessagingErrorSchema>>
  messagesConversations({
    int? page,
    int? perPage,
    String? search,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    if (page != null) {
      queryParameters['page'] = page.toString();
    }
    if (perPage != null) {
      queryParameters['per_page'] = perPage.toString();
    }
    if (search != null) {
      queryParameters['search'] = search;
    }

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/messages/conversations',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return ConversationPageSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Create Conversation
  ///
  /// `POST /api/mobile/protected/messages/conversations`
  Future<ApiResult<ConversationSummarySchema, MessagingErrorSchema>>
  messagesConversationCreate({
    required ConversationCreateSchema body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'POST',
      path: '/api/mobile/protected/messages/conversations',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return ConversationSummarySchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Get Conversation
  ///
  /// `GET /api/mobile/protected/messages/conversations/{conversation_id}`
  Future<ApiResult<ConversationSummarySchema, MessagingErrorSchema>>
  messagesConversationDetail({
    required String conversationId,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/messages/conversations/${Uri.encodeComponent(conversationId)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return ConversationSummarySchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Get Messages
  ///
  /// `GET /api/mobile/protected/messages/conversations/{conversation_id}/messages`
  Future<ApiResult<MessagePageSchema, MessagingErrorSchema>> messagesHistory({
    required String conversationId,
    int? page,
    int? perPage,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    if (page != null) {
      queryParameters['page'] = page.toString();
    }
    if (perPage != null) {
      queryParameters['per_page'] = perPage.toString();
    }

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/messages/conversations/${Uri.encodeComponent(conversationId)}/messages',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return MessagePageSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Post Message
  ///
  /// `POST /api/mobile/protected/messages/conversations/{conversation_id}/messages`
  Future<ApiResult<MessageSchema, MessagingErrorSchema>> messagesSend({
    required String conversationId,
    required SendMessageSchema body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/messages/conversations/${Uri.encodeComponent(conversationId)}/messages',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        switch (response.statusCode) {
          case 200 || 201:
            final json = jsonDecode(response.body);
            return MessageSchema.fromJson(json as Map<String, dynamic>);
          default:
            final json = jsonDecode(response.body);
            return MessageSchema.fromJson(json as Map<String, dynamic>);
        }
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422 || 429:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Patch Message
  ///
  /// `PATCH /api/mobile/protected/messages/conversations/{conversation_id}/messages/{message_id}`
  Future<ApiResult<MessageSchema, MessagingErrorSchema>> messagesEdit({
    required String conversationId,
    required String messageId,
    required EditMessageSchema body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'PATCH',
      path:
          '/api/mobile/protected/messages/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return MessageSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Remove Message
  ///
  /// `DELETE /api/mobile/protected/messages/conversations/{conversation_id}/messages/{message_id}`
  Future<ApiResult<MessageSchema, MessagingErrorSchema>> messagesDelete({
    required String conversationId,
    required String messageId,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'DELETE',
      path:
          '/api/mobile/protected/messages/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return MessageSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Post Read
  ///
  /// `POST /api/mobile/protected/messages/conversations/{conversation_id}/read`
  Future<ApiResult<ReadStateSchema, MessagingErrorSchema>> messagesRead({
    required String conversationId,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/messages/conversations/${Uri.encodeComponent(conversationId)}/read',
      headers: headers,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return ReadStateSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// List Recipients
  ///
  /// `GET /api/mobile/protected/messages/recipients`
  Future<ApiResult<PagedRecipientSchema, MessagingErrorSchema>>
  messagesRecipients({
    String? search,
    int? limit,
    int? offset,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    if (search != null) {
      queryParameters['search'] = search;
    }
    if (limit != null) {
      queryParameters['limit'] = limit.toString();
    }
    if (offset != null) {
      queryParameters['offset'] = offset.toString();
    }

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path: '/api/mobile/protected/messages/recipients',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return PagedRecipientSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Post Bulk Messages
  ///
  /// `POST /api/mobile/protected/messages/sessions/{session_slug}/bulk`
  Future<ApiResult<BulkMessageResponseSchema, MessagingErrorSchema>>
  messagesBulk({
    required String sessionSlug,
    required BulkSendMessageSchema body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/messages/sessions/${Uri.encodeComponent(sessionSlug)}/bulk',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return BulkMessageResponseSchema.fromJson(json as Map<String, dynamic>);
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422 || 429:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// List Session Participants
  ///
  /// `GET /api/mobile/protected/messages/sessions/{session_slug}/participants`
  Future<ApiResult<PagedSessionParticipantSchema, MessagingErrorSchema>>
  messagesSessionParticipants({
    required String sessionSlug,
    String? search,
    int? limit,
    int? offset,
    RequestOptions? options,
  }) async {
    final queryParameters = <String, String>{
      ...apiConfig.defaultQueryParameters,
    };
    final queryParametersList = <ApiQueryParameter>[];
    if (search != null) {
      queryParameters['search'] = search;
    }
    if (limit != null) {
      queryParameters['limit'] = limit.toString();
    }
    if (offset != null) {
      queryParameters['offset'] = offset.toString();
    }

    final headers = <String, String>{...apiConfig.defaultHeaders};

    final request = ApiRequest(
      method: 'GET',
      path:
          '/api/mobile/protected/messages/sessions/${Uri.encodeComponent(sessionSlug)}/participants',
      headers: headers,
      queryParameters: queryParameters,
      queryParametersList: queryParametersList,
      options: options,
    );

    return await execute(
      request,
      onSuccess: (response) {
        final json = jsonDecode(response.body);
        return PagedSessionParticipantSchema.fromJson(
          json as Map<String, dynamic>,
        );
      },
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 401 || 404 || 409 || 422:
            final json = jsonDecode(response.body);
            return MessagingErrorSchema.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }

  /// Send or unsend an Everyone message
  ///
  /// Keeper-only, ephemeral Everyone message event delivered via LiveKit.
  ///
  /// `POST /api/mobile/protected/messages/sessions/{session_slug}/everyone`
  Future<ApiResult<void, RoomErrorResponse>> totemMessagingEveryoneMessage({
    required String sessionSlug,
    required EveryoneMessageRequest body,
    RequestOptions? options,
  }) async {
    final headers = <String, String>{...apiConfig.defaultHeaders};
    headers['Content-Type'] = 'application/json';

    final request = ApiRequest(
      method: 'POST',
      path:
          '/api/mobile/protected/messages/sessions/${Uri.encodeComponent(sessionSlug)}/everyone',
      headers: headers,
      body: jsonEncode(body.toJson()),
      options: options,
    );

    return await execute(
      request,
      onSuccess: (_) {},
      onError: (response) {
        switch (response.statusCode) {
          case 400 || 403 || 404 || 500:
            final json = jsonDecode(response.body);
            return RoomErrorResponse.fromJson(json as Map<String, dynamic>);
          default:
            return null;
        }
      },
    );
  }
}
