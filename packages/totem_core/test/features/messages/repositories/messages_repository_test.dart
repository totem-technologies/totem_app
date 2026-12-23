import 'dart:convert';

import 'package:checks/checks.dart';
import 'package:degenerate_runtime/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';

import '../../../setup.dart';

ClientApi _api(RecordingClient client) => ClientApi(ApiConfig(client: client));

Map<String, Object?> _message(String id) => {
  'id': id,
  'conversation_id': 'conversation-1',
  'sender_id': 'sender-1',
  'text': 'Text $id',
  'sent_at': '2026-01-02T03:04:05Z',
  'client_message_id': 'client-$id',
};

Map<String, Object?> _messagePage(List<Map<String, Object?>> items) => {
  'items': items,
  'count': items.length,
};

void main() {
  setupAppConfig();

  group('ApiMessagesRepository', () {
    test('loads conversation metadata by id', () async {
      final client = RecordingClient(
        nextResponse: ApiResponse(
          statusCode: 200,
          body: jsonEncode({
            'id': 'conversation-1',
            'peer': {
              'name': 'Peer',
              'slug': 'peer-1',
              'profile_avatar_seed': 'seed',
              'profile_image': null,
            },
            'last_message': null,
            'latest_activity_at': null,
            'history_updated_at': '2026-01-02T03:04:05Z',
            'is_unread': true,
            'can_send': true,
          }),
        ),
      );
      final repository = ApiMessagesRepository(_api(client));

      final conversation = await repository.getConversation('conversation/1');

      check(conversation.id).equals('conversation-1');
      check(conversation.isUnread).isTrue();
      check(conversation.canSend).isTrue();
      check(client.requests.single.method).equals('GET');
      check(
        client.requests.single.path,
      ).equals('/api/mobile/protected/messages/conversations/conversation%2F1');
    });

    test('requests the requested message page and maps messages', () async {
      final client = RecordingClient(
        nextResponse: ApiResponse(
          statusCode: 200,
          body: jsonEncode(_messagePage([_message('message-1')])),
        ),
      );
      final repository = ApiMessagesRepository(_api(client));

      final page = await repository.getMessagePage(
        'conversation/1',
        page: 3,
        perPage: 12,
      );
      final messages = page.items;

      check(page.count).equals(1);
      check(messages).length.equals(1);
      check(messages.single.id).equals('message-1');
      check(messages.single.conversationId).equals('conversation-1');
      check(messages.single.senderId).equals('sender-1');
      check(messages.single.text).equals('Text message-1');
      check(client.requests.single.path).equals(
        '/api/mobile/protected/messages/conversations/conversation%2F1/messages',
      );
      check(
        client.requests.single.queryParameters,
      ).deepEquals({'page': '3', 'per_page': '12'});
    });

    test(
      'returns the complete message page without a separate identity request',
      () async {
        final client = RecordingClient(
          nextResponse: ApiResponse(
            statusCode: 200,
            body: jsonEncode(
              _messagePage([
                _message('newer'),
                _message('cursor'),
                _message('older'),
              ]),
            ),
          ),
        );
        final repository = ApiMessagesRepository(_api(client));

        final messages = (await repository.getMessagePage(
          'conversation-1',
        )).items;

        check(
          messages.map((message) => message.id).toList(),
        ).deepEquals(['newer', 'cursor', 'older']);
        check(client.requests).length.equals(1);
        check(
          client.requests.single.queryParameters,
        ).deepEquals({'page': '1', 'per_page': '50'});
      },
    );

    test(
      'sends one bulk request with every recipient and maps its response',
      () async {
        final client = RecordingClient(
          nextResponse: ApiResponse(
            statusCode: 200,
            body: jsonEncode({
              'items': [
                {..._message('bulk-1'), 'client_message_id': 'client-uuid-1'},
                {..._message('bulk-2'), 'client_message_id': 'client-uuid-2'},
              ],
            }),
          ),
        );
        final repository = ApiMessagesRepository(_api(client));

        final response = await repository.sendBulkMessage(
          'session-1',
          'hello',
          {
            'recipient-uuid-1': 'client-uuid-1',
            'recipient-uuid-2': 'client-uuid-2',
          },
        );

        check(
          response.items.map((message) => message.id).toList(),
        ).deepEquals(['bulk-1', 'bulk-2']);
        check(client.requests).length.equals(1);
        final request = client.requests.single;
        check(request.method).equals('POST');
        check(request.path).endsWith('/sessions/session-1/bulk');
        final body =
            jsonDecode(request.body! as String) as Map<String, dynamic>;
        check(body['text']).equals('hello');
        check((body['recipients'] as List<dynamic>).toList()).deepEquals([
          {
            'recipient_slug': 'recipient-uuid-1',
            'client_message_id': 'client-uuid-1',
          },
          {
            'recipient_slug': 'recipient-uuid-2',
            'client_message_id': 'client-uuid-2',
          },
        ]);
      },
    );

    test('surfaces a failed bulk message response', () async {
      final client = RecordingClient(
        nextResponse: ApiResponse(
          statusCode: 403,
          body: jsonEncode({'message': 'Not allowed'}),
        ),
      );
      final repository = ApiMessagesRepository(_api(client));

      await check(
        repository.sendBulkMessage('session-1', 'hello', {
          'recipient-uuid-1': 'client-uuid-1',
        }),
      ).throws<Object>();
      check(client.requests).length.equals(1);
    });

    test('surfaces a missing conversation history response', () async {
      final client = RecordingClient(
        nextResponse: ApiResponse(
          statusCode: 404,
          body: jsonEncode({'message': 'Not found'}),
        ),
      );
      final repository = ApiMessagesRepository(_api(client));

      await check(repository.getMessagePage('missing')).throws<Object>();
    });

    test('sends, edits, deletes, and marks a conversation as read', () async {
      final client = RecordingClient(
        onRequest: (request) => ApiResponse(
          statusCode: 200,
          body: request.path.endsWith('/read')
              ? jsonEncode({'is_unread': false})
              : jsonEncode(_message('message-1')),
        ),
      );
      final repository = ApiMessagesRepository(_api(client));

      final sent = await repository.sendMessage(
        'conversation-1',
        'hello',
        sessionSlug: 'session-1',
      );
      final edited = await repository.editMessage(
        'conversation-1',
        'message-1',
        'updated',
      );
      await repository.deleteMessage('conversation-1', 'message-1');
      await repository.markAsRead('conversation-1');

      check(sent.id).equals('message-1');
      check(edited.text).equals('Text message-1');
      check(
        client.requests.map((request) => request.method).toList(),
      ).deepEquals(['POST', 'PATCH', 'DELETE', 'POST']);
      final sentBody =
          jsonDecode(client.requests[0].body! as String)
              as Map<String, dynamic>;
      final editedBody =
          jsonDecode(client.requests[1].body! as String)
              as Map<String, dynamic>;
      check(sentBody['text']).equals('hello');
      check(sentBody['client_message_id']).isNotNull();
      check(sentBody['session_slug']).equals('session-1');
      check(editedBody['text']).equals('updated');
      check(client.requests[2].path).endsWith('/messages/message-1');
      check(client.requests[3].path).endsWith('/read');
    });
  });
}
