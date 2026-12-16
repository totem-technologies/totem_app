import 'package:totem_core/features/sessions/providers/session_cues_provider.dart';

class FakeSessionCuesService extends SessionCuesService {
  int actionPulseCount = 0;
  int sessionTransitionCueCount = 0;
  int totemReceivedCueCount = 0;

  @override
  Future<void> pulseActionCompletion() async {
    actionPulseCount += 1;
  }

  @override
  Future<void> playSessionTransitionCue() async {
    sessionTransitionCueCount += 1;
  }

  @override
  Future<void> playTotemReceivedCue() async {
    totemReceivedCueCount += 1;
  }

  @override
  void dispose() {}
}
