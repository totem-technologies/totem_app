// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'sessions.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<SpacesDiscoveryView, StoryArgs<SpacesDiscoveryView>>;
typedef _Scenario = SpacesDiscoveryViewScenario;
typedef _Defaults = SpacesDiscoveryViewDefaults;
typedef _Story = SpacesDiscoveryViewStory;
typedef _Args = SessionsStoryInputArgs;
final SpacesDiscoveryViewComponent =
    Component<SpacesDiscoveryView, StoryArgs<SpacesDiscoveryView>>(
      name: component.name ?? 'SpacesDiscoveryView',
      path: component.path ?? 'screens',
      docsBuilder: component.docsBuilder,
      docComment: r'''Pure data-in view for the Sessions discovery screen.

Rendered by both the production Sessions screen and Widgetbook stories.''',
      stories: [
        $Default..$generatedName = 'Default',
        $Filtered..$generatedName = 'Filtered',
        $MySessions..$generatedName = 'MySessions',
        $Empty..$generatedName = 'Empty',
      ],
    );
typedef SpacesDiscoveryViewScenario =
    Scenario<SpacesDiscoveryView, SessionsStoryInputArgs>;
typedef SpacesDiscoveryViewDefaults =
    Defaults<SpacesDiscoveryView, SessionsStoryInputArgs>;

class SpacesDiscoveryViewStory
    extends Story<SpacesDiscoveryView, SessionsStoryInputArgs> {
  SpacesDiscoveryViewStory({
    super.name,
    super.designLink,
    SetupBuilder<SpacesDiscoveryView, SessionsStoryInputArgs>? setup,
    super.modes,
    SessionsStoryInputArgs? args,
    StoryWidgetBuilder<SpacesDiscoveryView, SessionsStoryInputArgs>? builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? SessionsStoryInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class SessionsStoryInputArgs extends StoryArgs<SpacesDiscoveryView> {
  SessionsStoryInputArgs({
    Arg<SessionsCategoryFilter>? filter,
    Arg<bool>? mySessions,
  }) : this.filterArg = $initArg(
         'filter',
         filter,
         EnumArg<SessionsCategoryFilter>(
           SessionsCategoryFilter.all,
           values: SessionsCategoryFilter.values,
         ),
       )!,
       this.mySessionsArg = $initArg('mySessions', mySessions, BoolArg(false))!;

  SessionsStoryInputArgs.fixed({
    SessionsCategoryFilter filter = SessionsCategoryFilter.all,
    bool mySessions = false,
  }) : this.filterArg = $initArg('filter', Arg.fixed(filter), null)!,
       this.mySessionsArg = $initArg(
         'mySessions',
         Arg.fixed(mySessions),
         null,
       )!;

  final Arg<SessionsCategoryFilter> filterArg;

  final Arg<bool> mySessionsArg;

  SessionsCategoryFilter get filter => filterArg.value;

  bool get mySessions => mySessionsArg.value;

  @override
  List<Arg?> get list => [filterArg, mySessionsArg];
}
