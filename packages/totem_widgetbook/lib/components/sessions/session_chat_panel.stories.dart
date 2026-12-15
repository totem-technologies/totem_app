import 'package:material_ui/material_ui.dart';
import 'package:totem_core/auth/controllers/auth_controller.dart';
import 'package:totem_core/auth/models/auth_state.dart';
import 'package:totem_core/core/api/api_client/api_client.dart';
import 'package:totem_core/features/sessions/media/participant_info.dart';
import 'package:totem_core/features/sessions/models/session_chat_message.dart';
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

/// Messaging reads the signed-in user only to pick the local identity.
class _SignedOutAuthController extends AuthController {
  @override
  AuthState build() => AuthState.unauthenticated();

  @override
  bool get isAuthenticated => false;

  @override
  UserSchema? get user => null;

  @override
  Stream<AuthState> get authStateChanges => const Stream.empty();

  @override
  Future<void> logout() async {}

  @override
  Future<void> deleteAccount() async {}

  @override
  Future<void> checkExistingAuth() async {}
}

final _participants = [
  for (var index = 0; index < 4; index++)
    ParticipantInfo(
      sid: 'sid-$index',
      identity: catalogParticipantSlug(index),
      name: catalogParticipantNames[index],
    ),
];

List<SessionChatMessage> _messages({required bool keeper}) {
  final start = DateTime.utc(2026, 11, 4, 18).millisecondsSinceEpoch;
  final keeperParticipant = _participants.first;
  return [
    SessionChatMessage(
      id: 'message-1',
      message: 'Welcome, everyone. We will begin in a minute.',
      timestamp: start,
      sender: keeper,
      senderIdentity: keeperParticipant.identity,
      participant: keeperParticipant,
    ),
    SessionChatMessage(
      id: 'message-2',
      message: 'Tonight we are sharing moments when we felt at home.',
      timestamp: start + const Duration(minutes: 1).inMilliseconds,
      sender: keeper,
      senderIdentity: keeperParticipant.identity,
      participant: keeperParticipant,
    ),
  ];
}

final defaults = _Defaults(
  setup: (context, child, args) => Story.defaultSetup(
    context,
    SessionPanelFrame(
      key: ValueKey(args.keeper),
      sheet: args.sheet,
      overrides: [
        catalogUserProfiles(),
        authControllerProvider.overrideWith(_SignedOutAuthController.new),
        isCurrentUserKeeperProvider.overrideWithValue(args.keeper),
        keeperIdentityProvider.overrideWithValue(_participants.first.identity),
        localParticipantIdentityProvider.overrideWithValue(
          args.keeper
              ? _participants.first.identity
              : _participants[1].identity,
        ),
        sessionParticipantsProvider.overrideWithValue(_participants),
        sessionMessagesProvider.overrideWithValue(
          _messages(keeper: args.keeper),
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
