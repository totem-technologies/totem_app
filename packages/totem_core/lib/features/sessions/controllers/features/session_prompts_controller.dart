import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/repositories/session_prompts_repository.dart';

part 'session_prompts_controller.g.dart';

enum SessionPromptsFailure {
  conflict,
  authorization,
  validation,
  network,
  unknownOutcome,
  unexpected,
}

class SessionPromptsState {
  const SessionPromptsState({
    this.snapshot,
    this.loading = false,
    this.mutating = false,
    this.failure,
    this.message,
  });

  final SessionPromptsSchema? snapshot;
  final bool loading;
  final bool mutating;
  final SessionPromptsFailure? failure;
  final String? message;

  List<SessionPromptSchema> get prompts => snapshot?.prompts ?? const [];
  int? get revision => snapshot?.revision;

  SessionPromptsState copyWith({
    SessionPromptsSchema? snapshot,
    bool? loading,
    bool? mutating,
    SessionPromptsFailure? Function()? failure,
    String? Function()? message,
  }) {
    return SessionPromptsState(
      snapshot: snapshot ?? this.snapshot,
      loading: loading ?? this.loading,
      mutating: mutating ?? this.mutating,
      failure: failure != null ? failure() : this.failure,
      message: message != null ? message() : this.message,
    );
  }
}

/// The sole client-side owner of a session's prepared-prompt collection.
///
/// It is deliberately kept alive: an HTTP mutation belongs to the session, not
/// to the transient modal that started it.
@Riverpod(keepAlive: true)
class SessionPromptsController extends _$SessionPromptsController {
  Future<void>? _refreshInProgress;

  @override
  SessionPromptsState build(String sessionSlug) {
    unawaited(Future<void>.microtask(refresh));
    return const SessionPromptsState(loading: true);
  }

  Future<void> refresh() {
    if (state.mutating) return Future<void>.value();
    return _refreshInProgress ??= _loadPrompts().whenComplete(() {
      _refreshInProgress = null;
    });
  }

  Future<void> _loadPrompts() async {
    state = state.copyWith(
      loading: state.snapshot == null,
      failure: () => null,
      message: () => null,
    );
    try {
      final snapshot = await ref
          .read(sessionPromptsRepositoryProvider.notifier)
          .getPrompts(sessionSlug);
      if (!ref.mounted) return;
      state = state.copyWith(snapshot: snapshot, loading: false);
    } catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(
        loading: false,
        failure: () => _failureFor(error),
        message: () => _messageFor(error),
      );
    }
  }

  Future<bool> addPrompt(String text) => _mutate(
    (prompts) => [
      ..._updates(prompts),
      SessionPromptUpdateSchema(prompt: text),
    ],
  );

  Future<bool> editPrompt(int id, String text) => _mutate(
    (prompts) => [
      for (final prompt in prompts)
        SessionPromptUpdateSchema(
          id: Omittable(prompt.id),
          prompt: prompt.id == id ? text : prompt.prompt,
        ),
    ],
  );

  Future<bool> deletePrompt(int id) => _mutate(
    (prompts) => [
      for (final prompt in prompts)
        if (prompt.id != id)
          SessionPromptUpdateSchema(
            id: Omittable(prompt.id),
            prompt: prompt.prompt,
          ),
    ],
  );

  /// Moves [id] to [newIndex] using current state when the operation begins.
  Future<bool> reorderPrompt(int id, int newIndex) => _mutate((prompts) {
    final reordered = [...prompts];
    final oldIndex = reordered.indexWhere((prompt) => prompt.id == id);
    if (oldIndex < 0 || newIndex < 0 || newIndex >= reordered.length) {
      return _updates(reordered);
    }
    final prompt = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, prompt);
    return _updates(reordered);
  });

  List<SessionPromptUpdateSchema> _updates(List<SessionPromptSchema> prompts) =>
      [
        for (final prompt in prompts)
          SessionPromptUpdateSchema(
            id: Omittable(prompt.id),
            prompt: prompt.prompt,
          ),
      ];

  Future<bool> _mutate(
    List<SessionPromptUpdateSchema> Function(List<SessionPromptSchema>)
    operation,
  ) async {
    if (state.mutating || state.snapshot == null) return false;

    state = state.copyWith(
      mutating: true,
      failure: () => null,
      message: () => null,
    );
    var confirmed = false;
    try {
      final pendingRefresh = _refreshInProgress;
      await pendingRefresh;
      if (!ref.mounted) return false;
      if (pendingRefresh != null && state.failure != null) return false;

      final snapshot = state.snapshot;
      if (snapshot == null) return false;
      final body = SessionPromptsUpdateSchema(
        expectedRevision: snapshot.revision,
        prompts: operation(snapshot.prompts),
      );
      try {
        final updated = await ref
            .read(sessionPromptsRepositoryProvider.notifier)
            .updatePrompts(sessionSlug, body);
        if (!ref.mounted) return false;
        state = SessionPromptsState(snapshot: updated);
        confirmed = true;
      } on ApiError<dynamic, dynamic> catch (error) {
        if (!ref.mounted) return false;
        final current = error.error;
        if (current is SessionPromptsStaleRevisionSchema) {
          state = SessionPromptsState(
            snapshot: SessionPromptsSchema(
              revision: current.revision,
              prompts: current.prompts,
            ),
            failure: SessionPromptsFailure.conflict,
            message: current.messageOrDefault,
          );
        } else {
          final failure = _failureFor(error, mutation: true);
          await _recoverAfterFailure(failure);
        }
      } catch (error) {
        if (!ref.mounted) return false;
        await _recoverAfterFailure(_failureFor(error, mutation: true));
      }
    } finally {
      if (ref.mounted) state = state.copyWith(mutating: false);
    }
    return confirmed;
  }

  Future<void> _recoverAfterFailure(SessionPromptsFailure failure) async {
    try {
      final snapshot = await ref
          .read(sessionPromptsRepositoryProvider.notifier)
          .getPrompts(sessionSlug);
      if (!ref.mounted) return;
      state = SessionPromptsState(
        snapshot: snapshot,
        failure: failure,
        message: _messageForFailure(failure),
      );
    } catch (_) {
      if (!ref.mounted) return;
      // Keep only the confirmed snapshot. No optimistic draft is retained.
      state = SessionPromptsState(
        snapshot: state.snapshot,
        failure: failure,
        message: '${_messageForFailure(failure)} Unable to refresh prompts.',
      );
    }
  }

  SessionPromptsFailure _failureFor(Object error, {bool mutation = false}) {
    if (error is ApiError) {
      if (error.statusCode == 401 || error.statusCode == 403) {
        return SessionPromptsFailure.authorization;
      }
      if (error.statusCode == 409) return SessionPromptsFailure.conflict;
      if (error.statusCode >= 400 && error.statusCode < 500) {
        return SessionPromptsFailure.validation;
      }
      if (mutation && error.statusCode >= 500) {
        return SessionPromptsFailure.unknownOutcome;
      }
    }
    return mutation
        ? SessionPromptsFailure.unknownOutcome
        : SessionPromptsFailure.network;
  }

  String _messageFor(Object error) => _messageForFailure(_failureFor(error));

  String _messageForFailure(SessionPromptsFailure failure) => switch (failure) {
    SessionPromptsFailure.conflict =>
      'Prepared prompts changed elsewhere. Review the refreshed list and try again.',
    SessionPromptsFailure.authorization =>
      'You are not authorized to change these prompts.',
    SessionPromptsFailure.validation => 'This prompt change is not valid.',
    SessionPromptsFailure.unknownOutcome =>
      'The save may have succeeded. Review the prompt list before trying again.',
    SessionPromptsFailure.network =>
      'Could not save prompts. Check your connection and try again.',
    SessionPromptsFailure.unexpected => 'Could not save prompts.',
  };
}
