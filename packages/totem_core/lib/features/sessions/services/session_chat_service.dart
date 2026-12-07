import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:totem_core/core/errors/error_handler.dart';
import 'package:totem_core/features/sessions/models/session_chat_message.dart';
import 'package:totem_core/features/sessions/services/session_packet_router.dart';
import 'package:totem_core/features/sessions/transport/session_transport.dart';
import 'package:uuid/uuid.dart';

export 'package:totem_core/features/sessions/models/session_chat_message.dart';

enum ChatSendOutcome {
  sent,
  unauthorized,
  invalidRecipient,
  disconnected,
  invalidMessage,
  failed,
}

typedef _MessageKey = (String? sender, String id, String? recipient);

/// Session-local chat authority; panel selection and unread state are UI state.
class SessionChatService extends ChangeNotifier {
  SessionChatService({
    required this.sessionSlug,
    required this.transport,
    required this.keeperIdentity,
    required this.isKeeper,
    required this.isChatOpen,
    DateTime Function()? now,
    String Function()? createId,
  }) : _now = now ?? DateTime.now,
       _createId = createId ?? const Uuid().v4;

  final String sessionSlug;
  final SessionTransport? Function() transport;
  final String Function() keeperIdentity;
  final bool Function() isKeeper;
  final bool Function() isChatOpen;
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
      (message.senderIdentity, message.id, message.recipientIdentity);

  void add(SessionChatMessage message) {
    if (_disposed || !_seen.add(_key(message))) return;
    // Preserve reliable arrival order. Peer timestamps are display data, not
    // authority to reorder history or unread-message arrivals.
    _messages = List.unmodifiable([..._messages, message]);
    notifyListeners();
  }

  void receive(SessionTransportPacket packet) {
    final unsend = packet.topic == SessionCommunicationTopics.chatUnsend.topic;
    if (_disposed ||
        (!unsend && packet.topic != SessionCommunicationTopics.chat.topic)) {
      return;
    }
    try {
      final map = jsonDecode(utf8.decode(packet.bytes)) as Map<String, dynamic>;
      final sender = packet.senderIdentity;
      final keeper = keeperIdentity();
      final local = transport()?.localIdentity;
      if (sender == null || keeper.isEmpty) return;
      if (unsend) {
        if (map case {'sessionSlug': final String slug, 'id': final String id}
            when isChatOpen() &&
                sender == keeper &&
                local != null &&
                local != sender &&
                slug == sessionSlug &&
                id.isNotEmpty) {
          final recipient = map['recipientIdentity'];
          if (recipient == null || recipient == local) {
            _remove((sender, id, recipient == null ? null : local));
          }
        }
        return;
      }
      final message = SessionChatMessage.fromMap(
        map,
        packet.sender,
        senderIdentity: sender,
      );
      if (message.id.isEmpty || message.message.trim().isEmpty) return;
      if (message.isEveryoneThread) {
        if (sender != keeper) return;
      } else {
        final recipient = message.recipientIdentity;
        final fromKeeper =
            sender == keeper && recipient == local && local != keeper;
        final toKeeper =
            local == keeper && recipient == local && sender != keeper;
        if (local == null || (!fromKeeper && !toKeeper)) return;
      }
      add(message);
    } catch (error, stackTrace) {
      ErrorHandler.report(
        error,
        stackTrace: stackTrace,
        message: 'Invalid incoming chat packet',
        disposition: ErrorDisposition.expected,
      );
    }
  }

  Future<ChatSendOutcome> send(String text, {String? recipientIdentity}) async {
    final connection = transport();
    if (_disposed ||
        connection == null ||
        connection.localIdentity == null ||
        connection.connectionState !=
            SessionTransportConnectionState.connected) {
      return ChatSendOutcome.disconnected;
    }
    if (text.trim().isEmpty) return ChatSendOutcome.invalidMessage;
    final recipient = recipientIdentity == null || recipientIdentity.isEmpty
        ? null
        : recipientIdentity;
    final local = connection.localIdentity!;
    if (recipient == null) {
      if (!isKeeper()) return ChatSendOutcome.unauthorized;
    } else {
      if (recipient == local ||
          (!isKeeper() && recipient != keeperIdentity()) ||
          !connection.participants.any(
            (participant) =>
                participant.identity == recipient && !participant.isLocal,
          )) {
        return ChatSendOutcome.invalidRecipient;
      }
    }
    final message = SessionChatMessage(
      message: text,
      timestamp: _now().millisecondsSinceEpoch,
      id: _createId(),
      sender: true,
      senderIdentity: local,
      participant: connection.participants
          .where((p) => p.identity == local)
          .firstOrNull,
      recipientIdentity: recipient,
    );
    return await _publish(
      connection,
      SessionCommunicationTopics.chat,
      message.toMap(),
      recipient,
      () => add(message),
    );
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
    final connection = transport();
    if (_disposed ||
        connection == null ||
        connection.connectionState !=
            SessionTransportConnectionState.connected) {
      return ChatSendOutcome.disconnected;
    }
    if (!canUnsend(message)) return ChatSendOutcome.unauthorized;
    return await _unsending.putIfAbsent(
      message,
      () =>
          _publish(
            connection,
            SessionCommunicationTopics.chatUnsend,
            {
              'sessionSlug': sessionSlug,
              'id': message.id,
              'recipientIdentity': ?message.recipientIdentity,
            },
            message.recipientIdentity,
            () => _remove(_key(message)),
          ).whenComplete(() {
            _unsending.remove(message);
          }),
    );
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

  Future<ChatSendOutcome> _publish(
    SessionTransport connection,
    SessionCommunicationTopics topic,
    Map<String, dynamic> payload,
    String? recipient,
    VoidCallback onPublished,
  ) async {
    final generation = _generation;
    try {
      await connection
          .publish(
            SessionTransportPacket(
              bytes: utf8.encode(jsonEncode(payload)),
              topic: topic.topic,
              reliable: true,
              recipients: recipient == null ? const [] : [recipient],
            ),
          )
          .timeout(const Duration(seconds: 5));
      if (_disposed ||
          generation != _generation ||
          !identical(transport(), connection) ||
          (topic == SessionCommunicationTopics.chatUnsend && !isChatOpen())) {
        return ChatSendOutcome.disconnected;
      }
      lastError = null;
      onPublished();
      return ChatSendOutcome.sent;
    } catch (error) {
      if (!_disposed && generation == _generation) lastError = error;
      return ChatSendOutcome.failed;
    }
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
