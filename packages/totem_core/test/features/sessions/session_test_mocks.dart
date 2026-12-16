import 'dart:async';

import 'package:livekit_client/livekit_client.dart' hide ConnectionState;
import 'package:mocktail/mocktail.dart';

import 'package:totem_core/features/sessions/admission/declined_session_participants.dart';
import 'package:totem_core/features/sessions/controllers/core/session_controller.dart';

import 'package:totem_core/features/sessions/controllers/features/session_keeper_controller.dart';
import 'package:totem_core/features/sessions/controllers/features/session_messaging_controller.dart';

export 'controllers/core/session_controller_mock.dart';
export 'controllers/features/session_device_controller_mock.dart';

class FakeSessionAdmissionPreferences implements SessionAdmissionPreferences {
  FakeSessionAdmissionPreferences({this.readError});

  final values = <String, String>{};
  final writes = <(String key, String value)>[];
  final removals = <String>[];
  int get writeCount => writes.length;
  int failedReads = 0;
  bool writesSucceed = true;
  Error? readError;
  Completer<bool>? nextWrite;
  Completer<void>? writeStarted;
  Future<bool> Function(String key, String value)? beforeSet;
  Future<bool> Function(String key)? beforeRemove;

  @override
  String? getString(String key) {
    final error = readError;
    if (error != null) throw error;
    if (failedReads > 0) {
      failedReads--;
      throw StateError('unavailable');
    }
    return values[key];
  }

  @override
  Future<bool> setString(String key, String value) async {
    writes.add((key, value));
    final started = writeStarted;
    if (started != null && !started.isCompleted) started.complete();
    final pending = nextWrite;
    nextWrite = null;
    final succeeded =
        writesSucceed &&
        await (pending?.future ?? Future.syncValue(true)) &&
        await (beforeSet?.call(key, value) ?? Future.syncValue(true));
    if (succeeded) values[key] = value;
    return succeeded;
  }

  @override
  Future<bool> remove(String key) async {
    removals.add(key);
    final succeeded =
        writesSucceed &&
        await (beforeRemove?.call(key) ?? Future.syncValue(true));
    if (succeeded) values.remove(key);
    return succeeded;
  }
}

class MockSessionKeeperController extends Mock
    implements SessionKeeperController {}

class SessionKeeperControllerNotifierMock extends SessionKeeperController {
  SessionKeeperControllerNotifierMock(this.delegate);

  final SessionKeeperController delegate;

  @override
  void build(SessionController session) {}

  @override
  Future<void> passTotem({String? customPrompt, int? sessionPromptId}) =>
      delegate.passTotem(
        customPrompt: customPrompt,
        sessionPromptId: sessionPromptId,
      );

  @override
  Future<void> silenceIfNoLongerSpeaking() =>
      delegate.silenceIfNoLongerSpeaking();

  @override
  Future<void> acceptTotem() => delegate.acceptTotem();

  @override
  Future<void> reorder(List<String> order) => delegate.reorder(order);

  @override
  Future<void> forcePassTotem() => delegate.forcePassTotem();

  @override
  Future<void> setPrompt({
    String? customPrompt,
    int? sessionPromptId,
    bool clearPrompt = false,
  }) => delegate.setPrompt(
    customPrompt: customPrompt,
    sessionPromptId: sessionPromptId,
    clearPrompt: clearPrompt,
  );

  @override
  Future<bool> startSession({String? prompt}) =>
      delegate.startSession(prompt: prompt);

  @override
  Future<bool> endSession() => delegate.endSession();

  @override
  Future<void> removeParticipant(String identity) =>
      delegate.removeParticipant(identity);

  @override
  Future<void> banParticipant(String identity) =>
      delegate.banParticipant(identity);

  @override
  Future<void> unbanParticipant(String identity) =>
      delegate.unbanParticipant(identity);

  @override
  Future<void> muteParticipant(String identity) =>
      delegate.muteParticipant(identity);

  @override
  Future<void> disableParticipantCamera(String identity) =>
      delegate.disableParticipantCamera(identity);

  @override
  Future<void> muteEveryone() => delegate.muteEveryone();
}

class MockSessionMessagingController extends Mock
    implements SessionMessagingController {}

class MockSessionRoomState extends Mock implements SessionRoomState {}

class MockParticipant extends Mock implements Participant {}
