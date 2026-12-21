// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'home.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<ProductionHomeScreen, StoryArgs<ProductionHomeScreen>>;
typedef _Scenario = ProductionHomeScreenScenario;
typedef _Defaults = ProductionHomeScreenDefaults;
typedef _Story = ProductionHomeScreenStory;
typedef _Args = ProductionHomeInputArgs;
final ProductionHomeScreenComponent =
    Component<ProductionHomeScreen, StoryArgs<ProductionHomeScreen>>(
      name: component.name ?? 'ProductionHomeScreen',
      path: component.path ?? 'screens',
      docsBuilder: component.docsBuilder,
      docComment: r'''Catalog-only copy of the production Home screen
(packages/totem_app/lib/features/home/screens/home_screen.dart), kept as
the tablet baseline. Layout, spacing and breakpoints match the app,
including the raw width >= 600 checks.''',
      stories: [
        $Returning..$generatedName = 'Returning',
        $NewUser..$generatedName = 'NewUser',
      ],
    );
typedef ProductionHomeScreenScenario =
    Scenario<ProductionHomeScreen, ProductionHomeInputArgs>;
typedef ProductionHomeScreenDefaults =
    Defaults<ProductionHomeScreen, ProductionHomeInputArgs>;

class ProductionHomeScreenStory
    extends Story<ProductionHomeScreen, ProductionHomeInputArgs> {
  ProductionHomeScreenStory({
    super.name,
    super.designLink,
    SetupBuilder<ProductionHomeScreen, ProductionHomeInputArgs>? setup,
    super.modes,
    ProductionHomeInputArgs? args,
    StoryWidgetBuilder<ProductionHomeScreen, ProductionHomeInputArgs>? builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? ProductionHomeInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class ProductionHomeInputArgs extends StoryArgs<ProductionHomeScreen> {
  ProductionHomeInputArgs({
    Arg<bool>? newUser,
    Arg<bool>? ongoingSession,
    Arg<bool>? showBlog,
  }) : this.newUserArg = $initArg('newUser', newUser, BoolArg(false))!,
       this.ongoingSessionArg = $initArg(
         'ongoingSession',
         ongoingSession,
         BoolArg(true),
       )!,
       this.showBlogArg = $initArg('showBlog', showBlog, BoolArg(true))!;

  ProductionHomeInputArgs.fixed({
    bool newUser = false,
    bool ongoingSession = true,
    bool showBlog = true,
  }) : this.newUserArg = $initArg('newUser', Arg.fixed(newUser), null)!,
       this.ongoingSessionArg = $initArg(
         'ongoingSession',
         Arg.fixed(ongoingSession),
         null,
       )!,
       this.showBlogArg = $initArg('showBlog', Arg.fixed(showBlog), null)!;

  final Arg<bool> newUserArg;

  final Arg<bool> ongoingSessionArg;

  final Arg<bool> showBlogArg;

  bool get newUser => newUserArg.value;

  bool get ongoingSession => ongoingSessionArg.value;

  bool get showBlog => showBlogArg.value;

  @override
  List<Arg?> get list => [newUserArg, ongoingSessionArg, showBlogArg];
}
