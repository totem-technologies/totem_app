import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/models/session_participant_schema.dart';
import 'package:totem_core/features/messages/providers/inbox_unread_provider.dart';
import 'package:totem_core/features/messages/repositories/messages_repository.dart';
import 'package:uuid/uuid.dart';

part 'compose_to_participants_provider.g.dart';

class _BulkSendAttempt {
  const _BulkSendAttempt({
    required this.text,
    required this.recipients,
    required this.clientMessageIds,
  });

  final String text;
  final List<String> recipients;
  final Map<String, String> clientMessageIds;

  bool matches(String text, List<String> recipients) {
    if (this.text != text || this.recipients.length != recipients.length) {
      return false;
    }
    for (var index = 0; index < recipients.length; index++) {
      if (this.recipients[index] != recipients[index]) return false;
    }
    return true;
  }
}

enum SelectAllParticipantsResult { selected, limitExceeded, loadFailed }

class ComposeToParticipantsState {
  const ComposeToParticipantsState({
    required this.selected,
    this.isSending = false,
    this.participants = const [],
    this.participantCount = 0,
    this.isLoadingParticipants = false,
    this.participantError,
  });

  /// Recipient ids currently checked on the compose screen.
  ///
  /// Ids (not display names) so two people named "Emily" do not collide once
  /// this is wired to real session participants.
  final Set<String> selected;
  final bool isSending;
  final List<SessionParticipantSchema> participants;
  final int participantCount;
  final bool isLoadingParticipants;
  final Object? participantError;
  static const maxRecipients = 100;

  ComposeToParticipantsState copyWith({
    Set<String>? selected,
    bool? isSending,
    List<SessionParticipantSchema>? participants,
    int? participantCount,
    bool? isLoadingParticipants,
    Object? participantError,
    bool clearParticipantError = false,
  }) => ComposeToParticipantsState(
    selected: selected ?? this.selected,
    isSending: isSending ?? this.isSending,
    participants: participants ?? this.participants,
    participantCount: participantCount ?? this.participantCount,
    isLoadingParticipants: isLoadingParticipants ?? this.isLoadingParticipants,
    participantError: clearParticipantError
        ? null
        : participantError ?? this.participantError,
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
  static const _pageSize = 50;
  static const int maxRecipients = ComposeToParticipantsState.maxRecipients;
  String? _accountSlug;
  bool Function()? _isBuildActive;
  void Function()? _cancelBuild;
  var _didSeed = false;
  var _participantRequestActive = false;
  Future<bool>? _sending;
  _BulkSendAttempt? _activeAttempt;
  _BulkSendAttempt? _failedAttempt;

  @override
  ComposeToParticipantsState build(String sessionSlug) {
    _cancelBuild?.call();
    var buildActive = true;
    bool isBuildActive() => buildActive;
    _isBuildActive = isBuildActive;
    _cancelBuild = () => buildActive = false;
    ref.onDispose(_cancelBuild!);
    final auth = ref.watch(
      authControllerProvider.select(
        (auth) => (
          authenticated: auth.status == AuthStatus.authenticated,
          accountSlug: auth.user?.slug.value,
        ),
      ),
    );
    _accountSlug = auth.authenticated ? auth.accountSlug : null;
    _participantRequestActive = false;
    _didSeed = false;
    _sending = null;
    _activeAttempt = null;
    _failedAttempt = null;
    return const ComposeToParticipantsState(selected: {});
  }

  Future<void> loadParticipants() async {
    final isBuildActive = _isBuildActive;
    if (!ref.mounted ||
        isBuildActive == null ||
        !isBuildActive() ||
        _accountSlug == null ||
        _participantRequestActive ||
        state.isLoadingParticipants) {
      return;
    }
    final accountSlug = _accountSlug;
    _participantRequestActive = true;
    state = state.copyWith(
      isLoadingParticipants: true,
      clearParticipantError: true,
    );
    try {
      final page = await ref
          .read(messagesRepositoryProvider)
          .getSessionParticipants(
            sessionSlug,
            limit: _pageSize,
            offset: state.participants.length,
          );
      if (!ref.mounted || !isBuildActive() || _accountSlug != accountSlug) {
        return;
      }
      final participants = [...state.participants, ...page.items];
      state = state.copyWith(
        participants: participants,
        participantCount: page.count,
        isLoadingParticipants: false,
      );
      if (!_didSeed) {
        seedRecipients(
          page.items
              .where((p) => p.slug != null)
              .take(maxRecipients)
              .map((p) => p.slug!),
        );
      }
    } catch (error) {
      if (ref.mounted && isBuildActive() && _accountSlug == accountSlug) {
        state = state.copyWith(
          isLoadingParticipants: false,
          participantError: error,
        );
      }
    } finally {
      if (isBuildActive()) _participantRequestActive = false;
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
    final isBuildActive = _isBuildActive;
    if (isBuildActive == null || !isBuildActive() || state.isSending) {
      return SelectAllParticipantsResult.loadFailed;
    }
    while (state.participants.length < state.participantCount) {
      final previousLength = state.participants.length;
      await loadParticipants();
      if (!ref.mounted || !isBuildActive()) {
        return SelectAllParticipantsResult.loadFailed;
      }
      if (state.participantError != null ||
          state.participants.length <= previousLength) {
        return SelectAllParticipantsResult.loadFailed;
      }
    }
    if (state.participantError != null) {
      return SelectAllParticipantsResult.loadFailed;
    }
    final ids = state.participants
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
    final pending = _sending;
    final activeAttempt = _activeAttempt;
    if (pending != null) {
      return activeAttempt?.matches(message, recipients) ?? false
          ? pending
          : Future.syncValue(false);
    }
    final attempt = _newAttempt(message, recipients);
    _failedAttempt = attempt;
    return _startSend(attempt);
  }

  /// Retries the most recent failed action with its original text, selection,
  /// and client UUIDs, regardless of edits made to the current compose state.
  Future<bool> retryLastSend() {
    final pending = _sending;
    if (pending != null) return pending;
    final attempt = _failedAttempt;
    if (attempt == null) return Future.syncValue(false);
    return _startSend(attempt);
  }

  _BulkSendAttempt _newAttempt(String text, List<String> recipients) {
    final ids = {for (final id in recipients) id: const Uuid().v4()};
    return _BulkSendAttempt(
      text: text,
      recipients: List.unmodifiable(recipients),
      clientMessageIds: Map.unmodifiable(ids),
    );
  }

  Future<bool> _startSend(_BulkSendAttempt attempt) {
    final isBuildActive = _isBuildActive!;
    late final Future<bool> future;
    future = _send(
      attempt,
      _accountSlug,
      isBuildActive,
      () => identical(_sending, future),
    );
    _activeAttempt = attempt;
    _sending = future;
    return future;
  }

  Future<bool> _send(
    _BulkSendAttempt attempt,
    String? accountSlug,
    bool Function() isBuildActive,
    bool Function() isCurrentSend,
  ) async {
    if (!ref.mounted || !isBuildActive()) return false;
    state = state.copyWith(isSending: true);
    try {
      final response = await ref
          .read(messagesRepositoryProvider)
          .sendBulkMessage(sessionSlug, attempt.text, attempt.clientMessageIds);
      final requestedIds = attempt.clientMessageIds.values.toSet();
      final responseIds = response.items
          .map((item) => item.clientMessageId)
          .toSet();
      if (!ref.mounted ||
          !isBuildActive() ||
          _accountSlug != accountSlug ||
          responseIds.length != response.items.length ||
          responseIds.length != requestedIds.length ||
          !responseIds.containsAll(requestedIds)) {
        return false;
      }
      _failedAttempt = null;
      if (accountSlug != null) {
        try {
          await ref
              .read(inboxUnreadProvider(accountSlug).notifier)
              .refresh(clear: true, force: true);
        } catch (_) {}
      }
      return ref.mounted && isBuildActive() && _accountSlug == accountSlug;
    } catch (_) {
      if (ref.mounted &&
          isBuildActive() &&
          _accountSlug == accountSlug &&
          isCurrentSend()) {
        _failedAttempt = attempt;
      }
      return false;
    } finally {
      if (ref.mounted &&
          isBuildActive() &&
          _accountSlug == accountSlug &&
          isCurrentSend()) {
        _sending = null;
        _activeAttempt = null;
        state = state.copyWith(isSending: false);
      }
    }
  }
}
