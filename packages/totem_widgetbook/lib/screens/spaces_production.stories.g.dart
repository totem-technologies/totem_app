// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'spaces_production.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<
      ProductionSpacesDiscoveryScreen,
      StoryArgs<ProductionSpacesDiscoveryScreen>
    >;
typedef _Scenario = ProductionSpacesDiscoveryScreenScenario;
typedef _Defaults = ProductionSpacesDiscoveryScreenDefaults;
typedef _Story = ProductionSpacesDiscoveryScreenStory;
typedef _Args = ProductionSpacesInputArgs;
final ProductionSpacesDiscoveryScreenComponent =
    Component<
      ProductionSpacesDiscoveryScreen,
      StoryArgs<ProductionSpacesDiscoveryScreen>
    >(
      name: component.name ?? 'ProductionSpacesDiscoveryScreen',
      path: component.path ?? 'screens',
      docsBuilder: component.docsBuilder,
      docComment:
          r'''Catalog-only copy of the production Sessions discovery screen
(packages/totem_app/lib/features/spaces/screens/spaces_discovery_screen.dart),
kept as the tablet baseline. Above 600px width it uses the app's fixed
2-column grid with childAspectRatio 16/14 and 100px side padding.''',
      stories: [$Default..$generatedName = 'Default'],
    );
typedef ProductionSpacesDiscoveryScreenScenario =
    Scenario<ProductionSpacesDiscoveryScreen, ProductionSpacesInputArgs>;
typedef ProductionSpacesDiscoveryScreenDefaults =
    Defaults<ProductionSpacesDiscoveryScreen, ProductionSpacesInputArgs>;

class ProductionSpacesDiscoveryScreenStory
    extends Story<ProductionSpacesDiscoveryScreen, ProductionSpacesInputArgs> {
  ProductionSpacesDiscoveryScreenStory({
    super.name,
    super.designLink,
    SetupBuilder<ProductionSpacesDiscoveryScreen, ProductionSpacesInputArgs>?
    setup,
    super.modes,
    ProductionSpacesInputArgs? args,
    StoryWidgetBuilder<
      ProductionSpacesDiscoveryScreen,
      ProductionSpacesInputArgs
    >?
    builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? ProductionSpacesInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class ProductionSpacesInputArgs
    extends StoryArgs<ProductionSpacesDiscoveryScreen> {
  ProductionSpacesInputArgs({Arg<bool>? ongoingSession})
    : this.ongoingSessionArg = $initArg(
        'ongoingSession',
        ongoingSession,
        BoolArg(true),
      )!;

  ProductionSpacesInputArgs.fixed({bool ongoingSession = true})
    : this.ongoingSessionArg = $initArg(
        'ongoingSession',
        Arg.fixed(ongoingSession),
        null,
      )!;

  final Arg<bool> ongoingSessionArg;

  bool get ongoingSession => ongoingSessionArg.value;

  @override
  List<Arg?> get list => [ongoingSessionArg];
}
