import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/home/screens/home_view.dart';
import 'package:totem_widgetbook/design/screens/catalog_sessions_data.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'home.stories.g.dart';

/// RouteNames.home rendered with the production [HomeView].
const component = ComponentMeta(path: 'Screens/home');

const meta = Meta(HomeView.new, argsType: HomeStoryInput.new);

class HomeStoryInput {
  const HomeStoryInput({this.newUser = false, this.showBlog = true});

  /// New members see the welcome card instead of "Your next session".
  final bool newUser;

  final bool showBlog;
}

final defaults = _Defaults(
  setup: (context, child, args) =>
      Scaffold(body: SafeArea(bottom: false, child: child)),
  builder: (context, args) => HomeView(
    isNewUser: args.newUser,
    nextSession: args.newUser ? null : catalogNextSession(),
    upcomingSessions: catalogUpcomingSessions(),
    blogPost: args.showBlog ? catalogBlogPost : null,
    imageResolver: catalogImageResolver,
    onViewAllMySessions: () {},
    onViewAllUpcoming: () {},
    onViewAllBlogs: () {},
    onWelcomeTap: () {},
    onSessionTap: (_) {},
    onBlogTap: () {},
  ),
);

List<_Scenario> _viewportScenarios({required bool newUser}) => [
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
      args: _Args.fixed(newUser: newUser),
    ),
];

/// A returning member with a next session across phone and tablet sizes.
final $Returning = _Story(
  name: 'Returning user',
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args(newUser: BoolArg(false), showBlog: BoolArg(true)),
  scenarios: _viewportScenarios(newUser: false),
);

/// A new member sees the welcome card.
final $NewUser = _Story(
  name: 'New user',
  modes: [ViewportMode(TotemViewports.phone)],
  args: _Args.fixed(newUser: true),
  scenarios: _viewportScenarios(newUser: true),
);
