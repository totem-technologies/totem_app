import 'package:material_ui/material_ui.dart';
import 'package:totem_core/features/spaces/screens/spaces_discovery_view.dart';
import 'package:totem_widgetbook/design/screens/catalog_sessions_data.dart';
import 'package:totem_widgetbook/figma.dart';
import 'package:totem_widgetbook/viewports.dart';
import 'package:widgetbook/widgetbook.dart';

part 'sessions.stories.g.dart';

/// The Sessions tab is `RouteNames.spaces`, rendered with the production
/// [SpacesDiscoveryView].
const component = ComponentMeta(path: 'Screens/spaces');

const meta = Meta(SpacesDiscoveryView.new, argsType: SessionsStoryInput.new);

enum SessionsCategoryFilter {
  all(null),
  caregiving('Caregiving'),
  connection('Connection'),
  griefAndLoss('Grief and Loss');

  const SessionsCategoryFilter(this.category);

  final String? category;
}

class SessionsStoryInput {
  const SessionsStoryInput({
    this.filter = SessionsCategoryFilter.all,
    this.mySessions = false,
  });

  final SessionsCategoryFilter filter;

  /// Only the Sessions the member is attending.
  final bool mySessions;
}

final defaults = _Defaults(
  setup: (context, child, args) =>
      Scaffold(body: SafeArea(bottom: false, child: child)),
  builder: (context, args) {
    final selectedCategory = args.filter.category;
    final filtered = catalogUpcomingSessions().where((session) {
      if (args.mySessions && !session.attending) return false;
      if (selectedCategory != null && session.category != selectedCategory) {
        return false;
      }
      return true;
    }).toList();

    return SpacesDiscoveryView(
      sessions: filtered,
      categories: catalogCategories,
      selectedCategory: selectedCategory,
      isMySessionsSelected: args.mySessions,
      imageResolver: catalogImageResolver,
      onCategorySelected: (category) {
        final next = SessionsCategoryFilter.values.firstWhere(
          (f) => f.category == category,
          orElse: () => SessionsCategoryFilter.all,
        );
        args.filterArg.update(context, next);
      },
      onMySessionsTapped: () =>
          args.mySessionsArg.update(context, !args.mySessions),
      onSessionTap: (_) {},
    );
  },
);

_Story _state(
  String name, {
  SessionsCategoryFilter filter = SessionsCategoryFilter.all,
  bool mySessions = false,
  List<_Scenario> scenarios = const [],
}) {
  return _Story(
    name: name,
    designLink: figma('2315:8056'),
    args: _Args(
      filter: EnumArg(filter, values: SessionsCategoryFilter.values),
      mySessions: BoolArg(mySessions),
    ),
    modes: [ViewportMode(TotemViewports.phone)],
    scenarios: scenarios,
  );
}

/// Every upcoming Session, across phone and tablet viewports.
final $Default = _state(
  'All sessions',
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

final $Filtered = _state(
  'Filtered, Caregiving',
  filter: SessionsCategoryFilter.caregiving,
);

final $MySessions = _state('My sessions', mySessions: true);

/// A filter and "My Sessions" combination that leaves nothing.
final $Empty = _state(
  'Empty',
  filter: SessionsCategoryFilter.griefAndLoss,
  mySessions: true,
);
