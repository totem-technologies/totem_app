import 'package:totem_core/features/sessions/admission/admission_protocol.dart';
import 'package:totem_core/features/sessions/admission/keeper_admission_panel.dart';
import 'package:totem_widgetbook/utils/args.dart';
import 'package:totem_widgetbook/utils/session_panel_frame.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'keeper_admission_panel.stories.g.dart';

/// Keeper panel: the waiting-room queue opened from the queue button.
const meta = Meta(
  KeeperAdmissionPanel.new,
  argsType: KeeperAdmissionPanelInput.new,
);

const component = ComponentMeta(path: 'Components/Sessions');

class KeeperAdmissionPanelInput {
  const KeeperAdmissionPanelInput({
    this.waiting = 2,
    this.busy = false,
    this.sheet = false,
  });

  /// How many guests are waiting to join.
  final int waiting;

  /// Whether a decision is in flight.
  final bool busy;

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
  builder: (context, args) => KeeperAdmissionPanel(
    requests: [
      for (var index = 0; index < args.waiting; index++)
        AdmissionRequest(
          id: 'request-$index',
          senderIdentity: catalogParticipantSlug(index),
          recipientIdentity: 'catalog-keeper',
          expiresAt: DateTime.utc(2030),
          displayName:
              catalogParticipantNames[index % catalogParticipantNames.length],
        ),
    ],
    onDecision: (_, _) => asyncNoop(),
    onAdmitAll: noop,
    onClose: noop,
    busy: args.busy,
    sheet: args.sheet,
  ),
);

final $Default = _Story(modes: [ViewportMode(TotemViewports.desktop)]);

final $Empty = _Story(
  modes: [ViewportMode(TotemViewports.desktop)],
  args: _Args(waiting: IntArg(0)),
);

final $Sheet = _Story(
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(sheet: BoolArg(true)),
);
