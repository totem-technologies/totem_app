import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/repositories/session_repository.dart';
import 'package:totem_core/features/sessions/services/session_commands.dart';

/// Riverpod/backend boundary. Feature command services receive this explicitly.
class SessionCommandBackend
    implements SessionTurnBackend, SessionModerationBackend {
  SessionCommandBackend(this.ref, this.slug);
  final Ref ref;
  final String slug;
  @override
  Future<RoomState> pass(
    int version, {
    String? customPrompt,
    int? sessionPromptId,
  }) => ref
      .read(sessionRepositoryProvider)
      .passTotem(
        slug,
        version,
        roundMessage: customPrompt,
        sessionPromptId: sessionPromptId,
      );
  @override
  Future<RoomState> accept(int version) =>
      ref.read(sessionRepositoryProvider).acceptTotem(slug, version);
  @override
  Future<RoomState> reorder(int version, List<String> order) => ref
      .read(sessionRepositoryProvider)
      .reorderParticipants(slug, order, version);
  @override
  Future<RoomState> forcePass(int version) =>
      ref.read(sessionRepositoryProvider).forcePassTotem(slug, version);
  @override
  Future<RoomState> start(int version, {String? prompt}) => ref
      .read(sessionRepositoryProvider)
      .startSession(slug, version, prompt: prompt);
  @override
  Future<RoomState> end(int version) =>
      ref.read(sessionRepositoryProvider).endSession(slug, version);
  @override
  Future<RoomState> setPrompt(
    int version, {
    String? customPrompt,
    int? sessionPromptId,
    bool clearPrompt = false,
  }) => ref
      .read(sessionRepositoryProvider)
      .setSessionPrompt(
        slug,
        version,
        customPrompt: customPrompt,
        sessionPromptId: sessionPromptId,
        clearPrompt: clearPrompt,
      );
  @override
  Future<void> remove(String identity) =>
      ref.read(sessionRepositoryProvider).removeParticipant(slug, identity);
  @override
  Future<RoomState> ban(int version, String identity) => ref
      .read(sessionRepositoryProvider)
      .banParticipant(slug, identity, version);
  @override
  Future<RoomState> unban(int version, String identity) => ref
      .read(sessionRepositoryProvider)
      .unbanParticipant(slug, identity, version);
  @override
  Future<void> mute(String identity) =>
      ref.read(sessionRepositoryProvider).muteParticipant(slug, identity);
  @override
  Future<void> disableCamera(String identity) => ref
      .read(sessionRepositoryProvider)
      .disableParticipantCamera(slug, identity);
  @override
  Future<void> muteEveryone() =>
      ref.read(sessionRepositoryProvider).muteEveryone(slug);
}
