import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:totem_core/features/sessions/admission/declined_participants_modal.dart';
import 'package:totem_core/features/sessions/admission/declined_session_participants.dart';
import 'package:totem_widgetbook/utils/session_panel_frame.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'declined_participants.stories.g.dart';

/// Keeper panel: More options › Declined Participants.
const meta = Meta(
  DeclinedParticipants.new,
  argsType: DeclinedParticipantsInput.new,
);

const component = ComponentMeta(path: 'Components/Sessions');

const _sessionSlug = 'catalog-session';
const _keeper = 'catalog-keeper';

class DeclinedParticipantsInput {
  const DeclinedParticipantsInput({this.declined = 2, this.sheet = false});

  /// How many participants were declined permanently.
  final int declined;

  /// Presents the panel as the phone bottom sheet.
  final bool sheet;
}

/// In-memory declined list; Allow removes a participant.
class _CatalogDeclined extends DeclinedSessionParticipants {
  _CatalogDeclined(this._initial);

  final Set<String> _initial;

  @override
  Future<Set<String>> build(String sessionSlug, String keeperIdentity) =>
      SynchronousFuture(_initial);

  @override
  Future<void> allow(String identity) async {
    state = AsyncData({...?state.value}..remove(identity));
  }
}

final defaults = _Defaults(
  setup: (context, child, args) => Story.defaultSetup(
    context,
    SessionPanelFrame(
      // Fresh overrides per count.
      key: ValueKey(args.declined),
      sheet: args.sheet,
      overrides: [
        catalogUserProfiles(),
        declinedSessionParticipantsProvider(_sessionSlug, _keeper).overrideWith(
          () => _CatalogDeclined({
            for (var index = 0; index < args.declined; index++)
              catalogParticipantSlug(index),
          }),
        ),
      ],
      child: child,
    ),
    args,
  ),
  builder: (context, args) => DeclinedParticipants(
    sessionSlug: _sessionSlug,
    keeperIdentity: _keeper,
    sheet: args.sheet,
  ),
);

final $Default = _Story(modes: [ViewportMode(TotemViewports.desktop)]);

final $Empty = _Story(
  modes: [ViewportMode(TotemViewports.desktop)],
  args: _Args(declined: IntArg(0)),
);

final $Sheet = _Story(
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(sheet: BoolArg(true)),
);
