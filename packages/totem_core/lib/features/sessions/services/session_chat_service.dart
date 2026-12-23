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
  final Map<SessionChatMessage, Future<ChatSendOutcome>> _unsending = {};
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
    // LiveKit exposes the same empty sender metadata for Server API packets and
    // hidden participants. Neither origin can be authenticated from this SDK
    // event, so never treat a received packet as an authoritative Everyone event.
    if (_disposed || packet.topic != SessionCommunicationTopics.chat.topic) {
      return;
    }
  }

  Future<ChatSendOutcome> send(String text) async {
    final connection = transport();
    if (_disposed || !isChatOpen()) return ChatSendOutcome.disconnected;
    if (text.trim().isEmpty) return ChatSendOutcome.invalidMessage;
    if (!isKeeper()) return ChatSendOutcome.unauthorized;
    if (connection?.localIdentity == null ||
        connection?.connectionState !=
            SessionTransportConnectionState.connected) {
      return ChatSendOutcome.disconnected;
    }
    final local = connection!.localIdentity!;
    final message = SessionChatMessage(
      message: text,
      timestamp: _now().millisecondsSinceEpoch,
      id: _createId(),
      sender: true,
      senderIdentity: local,
      participant: connection.participants
          .where((p) => p.identity == local)
          .firstOrNull,
    );
    final generation = _generation;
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
      add(message);
      return ChatSendOutcome.sent;
    } catch (error) {
      if (!_disposed) lastError = error;
      return ChatSendOutcome.failed;
    }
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
        _remove(_key(message));
        return ChatSendOutcome.sent;
      } catch (error) {
        if (!_disposed) lastError = error;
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
    _unsending.clear();
    _messages = const [];
    super.dispose();
  }
}
