import 'package:material_ui/material_ui.dart' hide ConnectionState;

import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/controllers/core/session_state.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/providers/session_scope_provider.dart';
import 'package:totem_core/features/sessions/screens/session_chat_panel.dart';
import 'package:totem_widgetbook/utils/session_panel_frame.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'session_chat_panel.stories.g.dart';

/// The in-session Messaging panel, the reference for every keeper panel.
const meta = Meta(SessionChatPanel.new, argsType: SessionChatPanelInput.new);

const component = ComponentMeta(path: 'Components/Sessions');

class SessionChatPanelInput {
  const SessionChatPanelInput({this.keeper = true, this.sheet = false});

  /// Whether the viewer is the session's keeper.
  final bool keeper;

  /// Presents the panel as the phone bottom sheet.
  final bool sheet;
}

final _participants = [
  for (var index = 0; index < 4; index++)
    ParticipantInfo(
      sid: 'sid-$index',
      identity: catalogParticipantSlug(index),
      name: catalogParticipantNames[index],
    ),
];

final defaults = _Defaults(
  setup: (context, child, args) => Story.defaultSetup(
    context,
    SessionPanelFrame(
      key: ValueKey(args.keeper),
      sheet: args.sheet,
      overrides: [
        catalogUserProfiles(),
        currentSessionStateProvider.overrideWithValue(
          SessionRoomState(
            connection: const ConnectionState(
              phase: SessionPhase.connected,
              state: RoomConnectionState.connected,
            ),
            participants: ParticipantsState(
              participants: [
                for (var index = 0; index < _participants.length; index++)
                  ParticipantInfo(
                    sid: _participants[index].sid,
                    identity: _participants[index].identity,
                    name: _participants[index].name,
                    isLocal: args.keeper ? index == 0 : index == 1,
                  ),
              ],
            ),
            turn: SessionTurnState(
              roomState: RoomState(
                sessionSlug: 'catalog-session',
                version: 1,
                status: RoomStatus.active,
                turnState: TurnState.speaking,
                statusDetail: const RoomStateStatusDetailActive(ActiveDetail()),
                talkingOrder: const [],
                keeper: _participants.first.identity,
                roundNumber: 1,
              ),
            ),
          ),
        ),
      ],
      child: child,
    ),
    args,
  ),
  builder: (context, args) =>
      SessionChatPanel(embedded: !args.sheet, showDragHandle: args.sheet),
);

final $Default = _Story(modes: [ViewportMode(TotemViewports.desktop)]);

final $Participant = _Story(
  modes: [ViewportMode(TotemViewports.desktop)],
  args: _Args(keeper: BoolArg(false)),
);

final $Sheet = _Story(
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(sheet: BoolArg(true)),
);
