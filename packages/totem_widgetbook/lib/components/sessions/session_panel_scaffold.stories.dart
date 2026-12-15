import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/sessions/widgets/session_panel_scaffold.dart';
import 'package:totem_core/shared/widgets/session_button_style.dart';
import 'package:totem_widgetbook/utils/args.dart';
import 'package:totem_widgetbook/utils/session_panel_frame.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'session_panel_scaffold.stories.g.dart';

/// The shared layout of every keeper-facing session panel: Messaging,
/// Session Prompts, Waiting to join, Reorder, Banned and Declined
/// Participants.
const meta = Meta(
  SessionPanelScaffold.new,
  argsType: SessionPanelScaffoldInput.new,
);

const component = ComponentMeta(path: 'Components/Sessions');

class SessionPanelScaffoldInput {
  const SessionPanelScaffoldInput({
    this.title = 'Banned Participants',
    this.subtitle = 'Tap Unban to allow a participant to rejoin',
    this.rows = 3,
    this.footer = true,
    this.sheet = false,
  });

  final String title;
  final String subtitle;

  /// Participant rows in the body. `0` shows the empty state.
  final int rows;

  /// Whether the panel has pinned primary actions.
  final bool footer;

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
  builder: (context, args) => SessionPanelScaffold(
    title: args.title,
    subtitle: args.subtitle.isEmpty ? null : args.subtitle,
    onClose: noop,
    sheet: args.sheet,
    body: args.rows == 0
        ? const SingleChildScrollView(
            padding: sessionPanelBodyPadding,
            child: SessionPanelMessage('No participants yet'),
          )
        : ListView(
            shrinkWrap: args.sheet,
            padding: sessionPanelBodyPadding,
            children: [
              for (var index = 0; index < args.rows; index++)
                SessionPanelParticipantTile(
                  avatar: SessionPanelAvatar(
                    slug: catalogParticipantSlug(index),
                  ),
                  name:
                      catalogParticipantNames[index %
                          catalogParticipantNames.length],
                  highlighted: index == 0,
                  subtitle: index == 0 ? 'Speaking now' : null,
                  trailing: OutlinedButton(
                    onPressed: noop,
                    style: SessionButtonStyle.outlined(compact: true),
                    child: const Text('Unban'),
                  ),
                ),
            ],
          ),
    footer: args.footer
        ? ElevatedButton(
            onPressed: noop,
            style: SessionButtonStyle.filled(),
            child: const Text('Save'),
          )
        : null,
  ),
);

/// Docked on the right on desktop, like the Messaging panel.
final $Default = _Story(modes: [ViewportMode(TotemViewports.desktop)]);

final $Empty = _Story(
  modes: [ViewportMode(TotemViewports.desktop)],
  args: _Args(rows: IntArg(0), footer: BoolArg(false)),
);

/// The phone bottom sheet.
final $Sheet = _Story(
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(sheet: BoolArg(true)),
);
