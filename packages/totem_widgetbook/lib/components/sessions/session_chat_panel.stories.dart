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

/// The panel reads the room from providers, so the args are who is looking,
/// how the panel is presented, which thread is open, and the names that
/// stress the header and the thread switch chip.
class SessionChatPanelInput {
  const SessionChatPanelInput({
    this.keeper = true,
    this.sheet = false,
    this.privateThread = false,
    this.keeperName = 'Daisy Mccoy',
    this.participantName = 'Amara Okafor',
  });

  /// Whether the viewer is the session's keeper.
  final bool keeper;

  /// Presents the panel as the phone bottom sheet.
  final bool sheet;

  /// Opens the private thread between the keeper and [participantName].
  final bool privateThread;
  final String keeperName;

  /// The participant who views the panel when [keeper] is off.
  final String participantName;
}

const _longName =
    'Bartholomew Alexander Montgomery-Wellington of Northumberland';

/// An iPhone-sized phone with its notch and home indicator, so the sheet
/// shows how the panel clears the bottom safe area.
const _phone = ViewportData(
  name: 'Phone 390',
  width: 390,
  height: 844,
  pixelRatio: 3,
  platform: TargetPlatform.iOS,
  safeAreas: EdgeInsets.only(top: 47, bottom: 34),
);

/// The narrowest supported phone.
const _narrowPhone = ViewportData(
  name: 'Phone 320',
  width: 320,
  height: 568,
  pixelRatio: 2,
  platform: TargetPlatform.iOS,
  safeAreas: EdgeInsets.only(top: 20),
);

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

/// Opens the panel on a chosen thread; switching threads still works.
class _InitialThreadTarget extends SessionChatThreadTarget {
  _InitialThreadTarget(this.initial);

  final String? initial;

  @override
  String? build() {
    super.build();
    return initial;
  }
}

/// The keeper first, then the participant who views the panel when the
/// keeper is off.
List<ParticipantInfo> _participants(SessionChatPanelInputArgs args) => [
  for (var index = 0; index < 4; index++)
    ParticipantInfo(
      sid: 'sid-$index',
      identity: catalogParticipantSlug(index),
      name: switch (index) {
        0 => args.keeperName,
        1 => args.participantName,
        _ => catalogParticipantNames[index],
      },
    ),
];

List<SessionChatMessage> _messages(
  List<ParticipantInfo> participants, {
  required String localIdentity,
}) {
  final start = DateTime.utc(2026, 11, 4, 18).millisecondsSinceEpoch;
  final keeperParticipant = participants[0];
  final participant = participants[1];
  SessionChatMessage message(
    String id,
    String text,
    ParticipantInfo from, {
    required int minute,
    String? to,
  }) => SessionChatMessage(
    id: id,
    message: text,
    timestamp: start + Duration(minutes: minute).inMilliseconds,
    sender: from.identity == localIdentity,
    senderIdentity: from.identity,
    participant: from,
    recipientIdentity: to,
  );

  return [
    message(
      'message-1',
      'Welcome, everyone. We will begin in a minute.',
      keeperParticipant,
      minute: 0,
    ),
    message(
      'message-2',
      'Tonight we are sharing moments when we felt at home.',
      keeperParticipant,
      minute: 1,
    ),
    message(
      'private-1',
      'Could I share a little later today?',
      participant,
      minute: 2,
      to: keeperParticipant.identity,
    ),
    message(
      'private-2',
      'Of course. Let me know when you are ready.',
      keeperParticipant,
      minute: 3,
      to: participant.identity,
    ),
  ];
}

final defaults = _Defaults(
  setup: (context, child, args) {
    final participants = _participants(args);
    final keeper = participants[0].identity;
    final local = args.keeper ? keeper : participants[1].identity;
    return Story.defaultSetup(
      context,
      SessionPanelFrame(
        // A fresh room per arg combination; overrides are read once.
        key: ValueKey((
          args.keeper,
          args.privateThread,
          args.keeperName,
          args.participantName,
        )),
        sheet: args.sheet,
        overrides: [
          catalogUserProfiles(),
          authControllerProvider.overrideWith(_SignedOutAuthController.new),
          isCurrentUserKeeperProvider.overrideWithValue(args.keeper),
          keeperIdentityProvider.overrideWithValue(keeper),
          localParticipantIdentityProvider.overrideWithValue(local),
          sessionParticipantsProvider.overrideWithValue(participants),
          sessionMessagesProvider.overrideWithValue(
            _messages(participants, localIdentity: local),
          ),
          if (args.privateThread)
            sessionChatThreadTargetProvider.overrideWith(
              () => _InitialThreadTarget(
                args.keeper ? participants[1].identity : keeper,
              ),
            ),
        ],
        child: child,
      ),
      args,
    );
  },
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

/// The phone sheet at the common and the narrowest widths, with large text
/// and with names long enough to truncate.
List<_Scenario> _phoneScenarios({
  required bool keeper,
  required bool privateThread,
}) => [
  _Scenario(name: 'Phone 390', modes: [ViewportMode(_phone)]),
  _Scenario(name: 'Phone 320', modes: [ViewportMode(_narrowPhone)]),
  _Scenario(
    name: 'Text x1.5',
    modes: [ViewportMode(_phone), TextScaleMode(1.5)],
  ),
  _Scenario(
    name: 'Long name, Phone 320, text x1.5',
    modes: [ViewportMode(_narrowPhone), TextScaleMode(1.5)],
    args: _Args.fixed(
      keeper: keeper,
      sheet: true,
      privateThread: privateThread,
      keeperName: _longName,
      participantName: _longName,
    ),
  ),
];

/// A participant on Everyone, with the chip to message the keeper.
final $ParticipantEveryone = _Story(
  name: 'Participant, Everyone',
  modes: [ViewportMode(_phone)],
  args: _Args(keeper: BoolArg(false), sheet: BoolArg(true)),
  scenarios: _phoneScenarios(keeper: false, privateThread: false),
);

/// A participant in the keeper thread, with the chip back to Everyone.
final $ParticipantKeeperThread = _Story(
  name: 'Participant, Keeper thread',
  modes: [ViewportMode(_phone)],
  args: _Args(
    keeper: BoolArg(false),
    sheet: BoolArg(true),
    privateThread: BoolArg(true),
  ),
  scenarios: _phoneScenarios(keeper: false, privateThread: true),
);

/// The keeper in a private thread with a participant.
final $KeeperPrivateThread = _Story(
  name: 'Keeper, private thread',
  modes: [ViewportMode(_phone)],
  args: _Args(sheet: BoolArg(true), privateThread: BoolArg(true)),
  scenarios: _phoneScenarios(keeper: true, privateThread: true),
);
