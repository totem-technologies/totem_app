import 'package:totem_widgetbook/design/screens/catalog_sessions_data.dart';
import 'package:totem_widgetbook/design/screens/catalog_tab_shell.dart';
import 'package:totem_widgetbook/design/screens/home/home_screen.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'home.stories.g.dart';

/// RouteNames.home, as the app renders it today. Catalog copy of the
/// production Home screen, used as the tablet baseline.
const component = ComponentMeta(path: 'Screens/home');

const meta = Meta(ProductionHomeScreen.new, argsType: ProductionHomeInput.new);

class ProductionHomeInput {
  const ProductionHomeInput({
    this.newUser = false,
    this.ongoingSession = true,
    this.showBlog = true,
  });

  /// New members see the welcome card instead of "Your next session".
  final bool newUser;

  /// Shows the ongoing-session card above the bottom tab bar.
  final bool ongoingSession;

  final bool showBlog;
}

final defaults = _Defaults(
  setup: (context, child, args) => Story.defaultSetup(
    context,
    CatalogTabShell(
      selectedTab: CatalogTab.home,
      ongoingSessionTitle: args.ongoingSession
          ? catalogOngoingSessionTitle
          : null,
      child: child,
    ),
    args,
  ),
  builder: (context, args) => ProductionHomeScreen(
    newUser: args.newUser,
    nextSession: args.newUser ? null : catalogNextSession(),
    upcomingSessions: catalogUpcomingSessions(),
    blogPost: args.showBlog ? catalogBlogPost : null,
  ),
);

List<_Scenario> _viewportScenarios({
  required bool newUser,
  required bool ongoingSession,
}) => [
  for (final viewport in [
    TotemViewports.phone,
    TotemViewports.phoneLandscape,
    TotemViewports.tabletPortrait,
    TotemViewports.largeTabletPortrait,
    TotemViewports.tabletLandscape,
    TotemViewports.largeTabletLandscape,
  ])
    _Scenario(
      name: viewport.name,
      modes: [ViewportMode(viewport)],
      args: _Args.fixed(newUser: newUser, ongoingSession: ongoingSession),
    ),
];

/// A returning member with a next session, as in the tablet screenshots.
final $Returning = _Story(
  name: 'Returning user',
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(
    newUser: BoolArg(false),
    ongoingSession: BoolArg(true),
    showBlog: BoolArg(true),
  ),
  scenarios: _viewportScenarios(newUser: false, ongoingSession: true),
);

/// A new member sees the welcome card.
final $NewUser = _Story(
  name: 'New user',
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args.fixed(newUser: true, ongoingSession: false),
  scenarios: _viewportScenarios(newUser: true, ongoingSession: false),
);
