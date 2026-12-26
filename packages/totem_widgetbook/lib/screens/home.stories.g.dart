// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'home.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component = Component<HomeView, StoryArgs<HomeView>>;
typedef _Scenario = HomeViewScenario;
typedef _Defaults = HomeViewDefaults;
typedef _Story = HomeViewStory;
typedef _Args = HomeStoryInputArgs;
final HomeViewComponent = Component<HomeView, StoryArgs<HomeView>>(
  name: component.name ?? 'HomeView',
  path: component.path ?? 'screens',
  docsBuilder: component.docsBuilder,
  docComment: r'''Pure data-in view for the Home screen.

Rendered by both the production Home screen and Widgetbook stories.''',
  stories: [
    $Returning..$generatedName = 'Returning',
    $NewUser..$generatedName = 'NewUser',
  ],
);
typedef HomeViewScenario = Scenario<HomeView, HomeStoryInputArgs>;
typedef HomeViewDefaults = Defaults<HomeView, HomeStoryInputArgs>;

class HomeViewStory extends Story<HomeView, HomeStoryInputArgs> {
  HomeViewStory({
    super.name,
    super.designLink,
    SetupBuilder<HomeView, HomeStoryInputArgs>? setup,
    super.modes,
    HomeStoryInputArgs? args,
    StoryWidgetBuilder<HomeView, HomeStoryInputArgs>? builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? HomeStoryInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class HomeStoryInputArgs extends StoryArgs<HomeView> {
  HomeStoryInputArgs({Arg<bool>? newUser, Arg<bool>? showBlog})
    : this.newUserArg = $initArg('newUser', newUser, BoolArg(false))!,
      this.showBlogArg = $initArg('showBlog', showBlog, BoolArg(true))!;

  HomeStoryInputArgs.fixed({bool newUser = false, bool showBlog = true})
    : this.newUserArg = $initArg('newUser', Arg.fixed(newUser), null)!,
      this.showBlogArg = $initArg('showBlog', Arg.fixed(showBlog), null)!;

  final Arg<bool> newUserArg;

  final Arg<bool> showBlogArg;

  bool get newUser => newUserArg.value;

  bool get showBlog => showBlogArg.value;

  @override
  List<Arg?> get list => [newUserArg, showBlogArg];
}
