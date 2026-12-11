import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/sessions/widgets/banned_participants_modal.dart';
import 'package:totem_widgetbook/utils/args.dart';
import 'package:totem_widgetbook/utils/session_panel_frame.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'banned_participants.stories.g.dart';

/// Keeper panel: More options › Banned Participants.
const meta = Meta(
  BannedParticipants.new,
  argsType: BannedParticipantsInput.new,
);

const component = ComponentMeta(path: 'Components/Sessions');

class BannedParticipantsInput {
  const BannedParticipantsInput({this.banned = 3, this.sheet = false});

  /// How many participants are banned.
  final int banned;

  /// Presents the panel as the phone bottom sheet.
  final bool sheet;
}

final defaults = _Defaults(
  setup: (context, child, args) => Story.defaultSetup(
    context,
    SessionPanelFrame(
      sheet: args.sheet,
      overrides: [catalogUserProfiles()],
      child: child,
    ),
    args,
  ),
  builder: (context, args) => BannedParticipants(
    // Rebuilt per count so the catalog forgets earlier unbans.
    key: ValueKey(args.banned),
    participants: [
      for (var index = 0; index < args.banned; index++)
        catalogParticipantSlug(index),
    ],
    onUnban: (_) => asyncNoop(),
    onClose: noop,
    sheet: args.sheet,
  ),
);

final $Default = _Story(modes: [ViewportMode(TotemViewports.desktop)]);

final $Empty = _Story(
  modes: [ViewportMode(TotemViewports.desktop)],
  args: _Args(banned: IntArg(0)),
);

final $Sheet = _Story(
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(sheet: BoolArg(true)),
);
