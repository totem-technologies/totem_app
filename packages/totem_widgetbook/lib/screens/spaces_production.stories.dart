import 'package:totem_widgetbook/design/screens/catalog_sessions_data.dart';
import 'package:totem_widgetbook/design/screens/catalog_tab_shell.dart';
import 'package:totem_widgetbook/design/screens/spaces/spaces_discovery_screen.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'spaces_production.stories.g.dart';

/// RouteNames.spaces, as the app renders it today. Catalog copy of the
/// production Sessions screen. Screens/spaces is the separate Figma copy.
const component = ComponentMeta(
  name: 'Sessions (production)',
  path: 'Screens/spaces',
);

const meta = Meta(
  ProductionSpacesDiscoveryScreen.new,
  argsType: ProductionSpacesInput.new,
);

class ProductionSpacesInput {
  const ProductionSpacesInput({this.ongoingSession = true});

  /// Shows the ongoing-session card above the bottom tab bar.
  final bool ongoingSession;
}

final defaults = _Defaults(
  setup: (context, child, args) => Story.defaultSetup(
    context,
    CatalogTabShell(
      selectedTab: CatalogTab.sessions,
      ongoingSessionTitle: args.ongoingSession
          ? catalogOngoingSessionTitle
          : null,
      child: child,
    ),
    args,
  ),
  builder: (context, args) =>
      ProductionSpacesDiscoveryScreen(sessions: catalogUpcomingSessions()),
);

/// The Sessions tab with sample sessions, across phone and tablet sizes.
final $Default = _Story(
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(ongoingSession: BoolArg(true)),
  scenarios: [
    for (final viewport in [
      TotemViewports.phone,
      TotemViewports.phoneLandscape,
      TotemViewports.tabletPortrait,
      TotemViewports.largeTabletPortrait,
      TotemViewports.tabletLandscape,
      TotemViewports.largeTabletLandscape,
    ])
      _Scenario(name: viewport.name, modes: [ViewportMode(viewport)]),
  ],
);
