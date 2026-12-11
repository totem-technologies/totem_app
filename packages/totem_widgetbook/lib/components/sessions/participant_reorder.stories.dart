import 'package:material_ui/material_ui.dart' hide ConnectionState;
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/admission/admission_controllers.dart';
import 'package:totem_core/features/sessions/admission/keeper_admission_roster.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/widgets/participant_reorder_modal.dart';
import 'package:totem_widgetbook/utils/session_panel_frame.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'participant_reorder.stories.g.dart';

/// Keeper panel: More options › Reorder Participants.
const meta = Meta(
  ParticipantReorderWidget.new,
  argsType: ParticipantReorderInput.new,
);

const component = ComponentMeta(path: 'Components/Sessions');

const _sessionSlug = 'catalog-session';

class ParticipantReorderInput {
  const ParticipantReorderInput({
    this.participants = 5,
    this.speaking = 2,
    this.sheet = false,
  });

  /// Participants in the room, the keeper included.
  final int participants;

  /// Position of the participant who is speaking now (0 is the keeper).
  final int speaking;

  /// Presents the panel as the phone bottom sheet.
  final bool sheet;
}

class _CatalogRoster extends KeeperAdmissionRoster {
  _CatalogRoster(this._identities);

  final List<String> _identities;

  @override
  Future<KeeperAdmissionRosterStore> build(
    String sessionSlug,
    String keeperIdentity,
  ) async => KeeperAdmissionRosterStore()..replace(_identities, 0);
}

final defaults = _Defaults(
  setup: (context, child, args) {
    final count = args.participants.clamp(1, catalogParticipantNames.length);
    final identities = [
      for (var index = 0; index < count; index++) catalogParticipantSlug(index),
    ];
    final keeper = identities.first;
    final participants = [
      for (var index = 0; index < count; index++)
        ParticipantInfo(
          sid: 'sid-$index',
          identity: identities[index],
          name: catalogParticipantNames[index],
        ),
    ];
    final speaking = identities[args.speaking.clamp(0, count - 1)];
    final state = SessionRoomState(
      connection: const ConnectionState(
        phase: SessionPhase.connected,
        state: RoomConnectionState.connected,
      ),
      participants: ParticipantsState(participants: participants),
      turn: SessionTurnState(
        roomState: RoomState(
          sessionSlug: _sessionSlug,
          version: 1,
          status: RoomStatus.active,
          turnState: TurnState.speaking,
          statusDetail: const RoomStateStatusDetailActive(ActiveDetail()),
          talkingOrder: identities,
          keeper: keeper,
          currentSpeaker: Omittable(speaking),
          roundNumber: 1,
        ),
      ),
    );
    return Story.defaultSetup(
      context,
      SessionPanelFrame(
        // Fresh overrides per room.
        key: ValueKey((count, speaking)),
        sheet: args.sheet,
        overrides: [
          catalogUserProfiles(),
          currentSessionStateProvider.overrideWithValue(state),
          sessionParticipantsProvider.overrideWithValue(participants),
          keeperAdmissionRosterProvider(
            _sessionSlug,
            keeper,
          ).overrideWith(() => _CatalogRoster(identities)),
        ],
        child: child,
      ),
      args,
    );
  },
  builder: (context, args) => ParticipantReorderWidget(sheet: args.sheet),
);

final $Default = _Story(modes: [ViewportMode(TotemViewports.desktop)]);

final $Sheet = _Story(
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(sheet: BoolArg(true)),
);
