import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/models/bulk_message_recipient_schema.dart';
import 'package:totem_core/core/api/api_client/models/bulk_send_message_schema.dart';
import 'package:totem_core/core/errors/app_exceptions.dart';

import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/providers/session_participants_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:uuid/uuid.dart';

part 'compose_to_participants_provider.g.dart';

enum SelectAllParticipantsResult { selected, limitExceeded, loadFailed }

class ComposeToParticipantsState {
  const ComposeToParticipantsState({
    required this.selected,
    this.isSending = false,
  });

  /// Recipient ids currently checked on the compose screen.
  ///
  /// Ids (not display names) so two people named "Emily" do not collide once
  /// this is wired to real session participants.
  final Set<String> selected;
  final bool isSending;

  static const maxRecipients = 100;

  ComposeToParticipantsState copyWith({
    Set<String>? selected,
    bool? isSending,
  }) => ComposeToParticipantsState(
    selected: selected ?? this.selected,
    isSending: isSending ?? this.isSending,
  );
}

/// Compose state for broadcasting a message to a session's participants.
///
/// The family is keyed by [sessionSlug] so selection survives rebuilds even
/// when the recipient list is a freshly-allocated `List` from a future
/// backend provider. Do not key on the list itself — that would reset the
/// notifier on every rebuild.
@riverpod
class ComposeToParticipantsNotifier extends _$ComposeToParticipantsNotifier {
  static const int maxRecipients = ComposeToParticipantsState.maxRecipients;
  String? _accountSlug;

  var _didSeed = false;

  Future<bool>? _sending;
  BulkSendMessageSchema? _sendingRequest;
  BulkSendMessageSchema? _retryRequest;
  Object? lastSendError;

  @override
  ComposeToParticipantsState build(String sessionSlug) {
    final auth = ref.watch(
      authControllerProvider.select(
        (auth) => (
          authenticated: auth.status == AuthStatus.authenticated,
          accountSlug: auth.user?.slug.value,
        ),
      ),
    );
    _accountSlug = auth.authenticated ? auth.accountSlug : null;

    _didSeed = false;
    _sending = null;
    _sendingRequest = null;
    _retryRequest = null;
    ref.listen(sessionParticipantsProvider(sessionSlug), (previous, next) {
      if (!_didSeed && next.hasLoaded) {
        seedRecipients(
          next.items
              .where((participant) => participant.slug != null)
              .take(maxRecipients)
              .map((participant) => participant.slug!),
        );
      }
    });
    return const ComposeToParticipantsState(selected: {});
  }

  Future<void> loadParticipants() async {
    final accountSlug = _accountSlug;
    if (accountSlug == null) return;
    final provider = sessionParticipantsProvider(sessionSlug);
    await ref.read(provider.notifier).loadNextPage();
    if (!ref.mounted || _accountSlug != accountSlug) return;
    final participants = ref.read(provider);
    if (!_didSeed && participants.hasLoaded) {
      seedRecipients(
        participants.items
            .where((participant) => participant.slug != null)
            .take(maxRecipients)
            .map((participant) => participant.slug!),
      );
    }
  }

  /// Marks every [ids] entry selected the first time the compose screen
  /// loads. Later calls are ignored so chip toggles stay intact.
  void seedRecipients(Iterable<String> ids) {
    if (_didSeed) return;
    _didSeed = true;
    state = state.copyWith(selected: ids.take(maxRecipients).toSet());
  }

  bool toggleRecipient(String id) {
    final updated = Set<String>.from(state.selected);
    if (updated.contains(id)) {
      updated.remove(id);
    } else {
      if (updated.length >= maxRecipients) return false;
      updated.add(id);
    }
    state = state.copyWith(selected: updated);
    return true;
  }

  /// Loads all pages before selecting, leaving the selection unchanged on error
  /// or when the server's recipient limit would be exceeded.
  Future<SelectAllParticipantsResult> selectAllParticipants() async {
    final accountSlug = _accountSlug;
    if (!ref.mounted || accountSlug == null || state.isSending) {
      return SelectAllParticipantsResult.loadFailed;
    }
    final participantsProvider = sessionParticipantsProvider(sessionSlug);
    while (true) {
      final participants = ref.read(participantsProvider);
      if (participants.error != null) {
        return SelectAllParticipantsResult.loadFailed;
      }
      if (participants.hasLoaded && participants.count > maxRecipients) {
        return SelectAllParticipantsResult.limitExceeded;
      }
      if (participants.hasLoaded &&
          participants.items.length >= participants.count) {
        break;
      }
      final previousLength = participants.items.length;
      await ref.read(participantsProvider.notifier).loadNextPage();
      if (!ref.mounted || _accountSlug != accountSlug) {
        return SelectAllParticipantsResult.loadFailed;
      }
      final updated = ref.read(participantsProvider);
      if (updated.error != null || updated.items.length <= previousLength) {
        return SelectAllParticipantsResult.loadFailed;
      }
    }
    if (_accountSlug != accountSlug) {
      return SelectAllParticipantsResult.loadFailed;
    }
    final ids = ref
        .read(participantsProvider)
        .items
        .where((participant) => participant.slug != null)
        .map((participant) => participant.slug!)
        .toSet();
    if (ids.length > maxRecipients) {
      return SelectAllParticipantsResult.limitExceeded;
    }
    state = state.copyWith(selected: ids);
    return SelectAllParticipantsResult.selected;
  }

  /// Starts a new user send action using the current text and selection.
  /// Failed attempts can be retried explicitly with [retryLastSend].
  Future<bool> send(String message) {
    final recipients = state.selected.toList()..sort();
    if (_accountSlug == null ||
        recipients.isEmpty ||
        recipients.length > maxRecipients) {
      return Future.syncValue(false);
    }
    if (_sending case final pending?) {
      final sendingRequest = _sendingRequest!;
      return sendingRequest.text == message &&
              _recipientsMatch(sendingRequest, recipients)
          ? pending
          : Future.syncValue(false);
    }
    final retryRequest = _retryRequest;
    final request =
        retryRequest != null &&
            retryRequest.text == message &&
            _recipientsMatch(retryRequest, recipients)
        ? retryRequest
        : _newRequest(message, recipients);
    _retryRequest = request;
    return _startSend(request);
  }

  /// Retries the last failed request, including its original client IDs.
  Future<bool> retryLastSend() {
    if (_sending case final pending?) return pending;
    final request = _retryRequest;
    if (request == null) return Future.syncValue(false);
    return _startSend(request);
  }

  bool _recipientsMatch(
    BulkSendMessageSchema request,
    List<String> recipients,
  ) {
    final requestRecipients = request.recipients
        .map((recipient) => recipient.recipientSlug)
        .toSet();
    final recipientSet = recipients.toSet();
    return requestRecipients.length == request.recipients.length &&
        recipientSet.length == recipients.length &&
        requestRecipients.length == recipientSet.length &&
        requestRecipients.containsAll(recipientSet);
  }

  BulkSendMessageSchema _newRequest(String text, List<String> recipients) =>
      BulkSendMessageSchema(
        text: text,
        recipients: [
          for (final id in recipients)
            BulkMessageRecipientSchema(
              recipientSlug: id,
              clientMessageId: const Uuid().v4(),
            ),
        ],
      );

  Future<bool> _startSend(BulkSendMessageSchema request) {
    final completer = Completer<bool>();
    final future = completer.future;
    _sending = future;
    _sendingRequest = request;
    _send(request, _accountSlug, () => identical(_sending, future)).then(
      completer.complete,
      onError: (Object error, StackTrace stackTrace) {
        completer.completeError(error, stackTrace);
      },
    );
    return future;
  }

  Future<bool> _send(
    BulkSendMessageSchema request,
    String? accountSlug,
    bool Function() isCurrentSend,
  ) async {
    if (!ref.mounted || _accountSlug != accountSlug || !isCurrentSend()) {
      return false;
    }
    state = state.copyWith(isSending: true);
    lastSendError = null;
    try {
      final response = await ref
          .read(messagesRepositoryProvider)
          .sendBulkMessage(sessionSlug, request.text, {
            for (final recipient in request.recipients)
              recipient.recipientSlug: recipient.clientMessageId,
          });
      final requestedIds = request.recipients
          .map((recipient) => recipient.clientMessageId)
          .toSet();
      final responseIds = response.items
          .map((item) => item.clientMessageId)
          .toSet();
      if (!ref.mounted || _accountSlug != accountSlug) return false;
      if (responseIds.length != response.items.length ||
          responseIds.length != requestedIds.length ||
          !responseIds.containsAll(requestedIds)) {
        _retryRequest = request;
        lastSendError = AppDataException(
          'Bulk message response did not match the request',
          code: 'INVALID_BULK_MESSAGE_RESPONSE',
        );
        return false;
      }
      _retryRequest = null;
      if (accountSlug != null) {
        try {
          await ref
              .read(inboxUnreadProvider(accountSlug).notifier)
              .refresh(clear: true, force: true);
        } catch (_) {}
      }
      return ref.mounted && _accountSlug == accountSlug && isCurrentSend();
    } catch (error) {
      if (ref.mounted && _accountSlug == accountSlug && isCurrentSend()) {
        _retryRequest = request;
        lastSendError = error;
      }
      return false;
    } finally {
      if (ref.mounted && _accountSlug == accountSlug && isCurrentSend()) {
        _sending = null;
        _sendingRequest = null;
        state = state.copyWith(isSending: false);
      }
    }
  }
}
