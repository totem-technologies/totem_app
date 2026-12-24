import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';

import 'package:totem_core/features/sessions/models/session_chat_message.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';
import 'package:uuid/uuid.dart';

export 'package:totem_core/features/sessions/models/session_chat_message.dart';

enum ChatSendOutcome {
  sent,
  unauthorized,
  disconnected,
  invalidMessage,
  failed,
}

typedef _MessageKey = (String? sender, String id);

/// Session-local chat authority; panel selection and unread state are UI state.
class SessionChatService extends ChangeNotifier {
  SessionChatService({
    required this.transport,
    required this.keeperIdentity,
    required this.isKeeper,
    required this.isChatOpen,
    required this.sendEveryoneMessage,
    DateTime Function()? now,
    String Function()? createId,
  }) : _now = now ?? DateTime.now,
       _createId = createId ?? const Uuid().v4;

  final SessionTransport? Function() transport;
  final String Function() keeperIdentity;
  final bool Function() isKeeper;
  final bool Function() isChatOpen;
  final Future<void> Function(EveryoneMessageRequest request)
  sendEveryoneMessage;
  final DateTime Function() _now;
  final String Function() _createId;
  // Seen keys are retained after removal; adding a key before delivery also
  // prevents an out-of-order original from appearing.
  final Set<_MessageKey> _seen = {};
  final Set<String> _sendingIds = {};
  final Set<String> _confirmedSends = {};
  final Set<String> _confirmedUnsendIds = {};
  final Map<SessionChatMessage, Future<ChatSendOutcome>> _unsending = {};
  final Map<String, String> _retryIds = {};
  List<SessionChatMessage> _messages = const [];
  List<SessionChatMessage> get messages => _messages;
  Object? lastError;
  bool _disposed = false;
  int _generation = 0;

  _MessageKey _key(SessionChatMessage message) =>
      (message.senderIdentity, message.id);

  void add(SessionChatMessage message) {
    if (_disposed || !_seen.add(_key(message))) return;
    // Preserve reliable arrival order. Peer timestamps are display data, not
    // authority to reorder history or unread-message arrivals.
    _messages = List.unmodifiable([..._messages, message]);
    notifyListeners();
  }

  void receive(SessionTransportPacket packet) {
    if (_disposed ||
        packet.topic != SessionCommunicationTopics.everyoneMessage.topic ||
        packet.sender != null ||
        packet.senderIdentity != null) {
      return;
    }

    // LiveKit gives server-published data empty participant metadata. Hidden
    // participants are indistinguishable here; room policy is responsible for
    // preventing them from publishing server-shaped Everyone events.
    try {
      final json = jsonDecode(utf8.decode(packet.bytes));
      if (json is! Map<String, dynamic>) return;
      final action = json['action'];
      final messageId = json['message_id'];
      if (messageId is! String || messageId.isEmpty) return;

      final identity = keeperIdentity();
      if (identity.isEmpty) return;
      if (action == 'send' && EveryoneMessageSentPayload.canParse(json)) {
        final payload = EveryoneMessageSentPayload.fromJson(json);
        final isLocalEcho =
            (_sendingIds.contains(payload.messageId) ||
                _retryIds.containsValue(payload.messageId)) &&
            transport()?.localIdentity == identity;
        if (isLocalEcho) _confirmedSends.add(payload.messageId);
        add(
          SessionChatMessage(
            message: payload.message,
            timestamp: _now().millisecondsSinceEpoch,
            id: payload.messageId,
            sender: isLocalEcho,
            senderIdentity: identity,
            participant: transport()?.participants
                .where((participant) => participant.identity == identity)
                .firstOrNull,
          ),
        );
      } else if (action == 'unsend' &&
          EveryoneMessageUnsentPayload.canParse(json)) {
        final payload = EveryoneMessageUnsentPayload.fromJson(json);
        if (identity == transport()?.localIdentity) {
          _confirmedUnsendIds.add(payload.messageId);
        }
        _remove((identity, payload.messageId));
      }
    } on FormatException {
      return;
    }
  }

  Future<ChatSendOutcome> send(String text) async {
    final connection = transport();
    if (_disposed || !isChatOpen()) return ChatSendOutcome.disconnected;
    if (text.trim().isEmpty || text.runes.length > 2000) {
      return ChatSendOutcome.invalidMessage;
    }
    if (!isKeeper()) return ChatSendOutcome.unauthorized;
    final retryId = _retryIds[text];
    if (retryId != null && _confirmedSends.remove(retryId)) {
      _retryIds.remove(text);
      lastError = null;
      return ChatSendOutcome.sent;
    }
    if (connection?.localIdentity == null ||
        connection?.connectionState !=
            SessionTransportConnectionState.connected) {
      return ChatSendOutcome.disconnected;
    }
    final local = connection!.localIdentity!;
    final message = SessionChatMessage(
      message: text,
      timestamp: _now().millisecondsSinceEpoch,
      id: retryId ?? _createId(),
      sender: true,
      senderIdentity: local,
      participant: connection.participants
          .where((p) => p.identity == local)
          .firstOrNull,
    );
    final generation = _generation;
    _sendingIds.add(message.id);
    _confirmedSends.remove(message.id);
    try {
      await sendEveryoneMessage(
        EveryoneMessageRequest(
          action: EveryoneMessageRequestAction.send,
          messageId: message.id,
          message: Omittable(text),
        ),
      );
      if (_disposed || generation != _generation || !isChatOpen()) {
        return ChatSendOutcome.disconnected;
      }
      lastError = null;
      _confirmedSends.remove(message.id);
      _retryIds.remove(text);
      _addLocalMessage(message);
      return ChatSendOutcome.sent;
    } catch (error) {
      if (_disposed || generation != _generation) {
        return ChatSendOutcome.disconnected;
      }
      if (_confirmedSends.remove(message.id)) {
        lastError = null;
        _retryIds.remove(text);
        return ChatSendOutcome.sent;
      }
      lastError = error;
      _retryIds[text] = message.id;
      return ChatSendOutcome.failed;
    } finally {
      _sendingIds.remove(message.id);
    }
  }

  void _addLocalMessage(SessionChatMessage message) {
    final key = _key(message);
    if (_seen.add(key)) {
      _messages = List.unmodifiable([..._messages, message]);
      notifyListeners();
      return;
    }

    final index = _messages.indexWhere((existing) => _key(existing) == key);
    if (index == -1) return;
    final updated = [..._messages];
    updated[index] = message;
    _messages = List.unmodifiable(updated);
    notifyListeners();
  }

  bool canUnsend(SessionChatMessage message) {
    final local = transport()?.localIdentity;
    return !_disposed &&
        isChatOpen() &&
        isKeeper() &&
        local == keeperIdentity() &&
        message.isOwnedBy(local) &&
        _messages.contains(message);
  }

  Future<ChatSendOutcome> unsend(SessionChatMessage message) async {
    if (_disposed || !isChatOpen()) return ChatSendOutcome.disconnected;
    if (!canUnsend(message)) return ChatSendOutcome.unauthorized;
    return await _unsending.putIfAbsent(message, () async {
      final generation = _generation;
      try {
        await sendEveryoneMessage(
          EveryoneMessageRequest(
            action: EveryoneMessageRequestAction.unsend,
            messageId: message.id,
          ),
        );
        if (_disposed || generation != _generation || !isChatOpen()) {
          return ChatSendOutcome.disconnected;
        }
        lastError = null;
        _confirmedUnsendIds.remove(message.id);
        _remove(_key(message));
        return ChatSendOutcome.sent;
      } catch (error) {
        if (_disposed || generation != _generation) {
          return ChatSendOutcome.disconnected;
        }
        if (_confirmedUnsendIds.remove(message.id)) {
          lastError = null;
          return ChatSendOutcome.sent;
        }
        lastError = error;
        return ChatSendOutcome.failed;
      } finally {
        _unsending.remove(message);
      }
    });
  }

  void _remove(_MessageKey key) {
    _seen.add(key);
    final remaining = _messages
        .where((message) => _key(message) != key)
        .toList();
    if (remaining.length == _messages.length) return;
    _messages = List.unmodifiable(remaining);
    notifyListeners();
  }

  void cancelPending() {
    _generation++;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    cancelPending();
    _seen.clear();
    _sendingIds.clear();
    _confirmedSends.clear();
    _confirmedUnsendIds.clear();
    _retryIds.clear();
    _unsending.clear();
    _messages = const [];
    super.dispose();
  }
}
