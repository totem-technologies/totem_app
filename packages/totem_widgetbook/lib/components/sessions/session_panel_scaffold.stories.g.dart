// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'session_panel_scaffold.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<SessionPanelScaffold, StoryArgs<SessionPanelScaffold>>;
typedef _Scenario = SessionPanelScaffoldScenario;
typedef _Defaults = SessionPanelScaffoldDefaults;
typedef _Story = SessionPanelScaffoldStory;
typedef _Args = SessionPanelScaffoldInputArgs;
final SessionPanelScaffoldComponent =
    Component<SessionPanelScaffold, StoryArgs<SessionPanelScaffold>>(
      name: component.name ?? 'SessionPanelScaffold',
      path: component.path ?? 'components/sessions',
      docsBuilder: component.docsBuilder,
      docComment: r'''The layout every keeper-facing session panel shares: a
[SessionPanelHeader], a scrollable [body] and an optional [footer] on the
cream panel surface.

On wide layouts it fills the right-hand side panel card; on phones it is
the content of a bottom sheet, with [sheet] adding the drag handle and
letting the sheet size itself to its content.''',
      stories: [
        $Default..$generatedName = 'Default',
        $Empty..$generatedName = 'Empty',
        $Sheet..$generatedName = 'Sheet',
      ],
    );
typedef SessionPanelScaffoldScenario =
    Scenario<SessionPanelScaffold, SessionPanelScaffoldInputArgs>;
typedef SessionPanelScaffoldDefaults =
    Defaults<SessionPanelScaffold, SessionPanelScaffoldInputArgs>;

class SessionPanelScaffoldStory
    extends Story<SessionPanelScaffold, SessionPanelScaffoldInputArgs> {
  SessionPanelScaffoldStory({
    super.name,
    super.designLink,
    SetupBuilder<SessionPanelScaffold, SessionPanelScaffoldInputArgs>? setup,
    super.modes,
    SessionPanelScaffoldInputArgs? args,
    StoryWidgetBuilder<SessionPanelScaffold, SessionPanelScaffoldInputArgs>?
    builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? SessionPanelScaffoldInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class SessionPanelScaffoldInputArgs extends StoryArgs<SessionPanelScaffold> {
  SessionPanelScaffoldInputArgs({
    Arg<String>? title,
    Arg<String>? subtitle,
    Arg<int>? rows,
    Arg<bool>? footer,
    Arg<bool>? sheet,
  }) : this.titleArg = $initArg(
         'title',
         title,
         StringArg('Banned Participants'),
       )!,
       this.subtitleArg = $initArg(
         'subtitle',
         subtitle,
         StringArg('Tap Unban to allow a participant to rejoin'),
       )!,
       this.rowsArg = $initArg('rows', rows, IntArg(3))!,
       this.footerArg = $initArg('footer', footer, BoolArg(true))!,
       this.sheetArg = $initArg('sheet', sheet, BoolArg(false))!;

  SessionPanelScaffoldInputArgs.fixed({
    String title = 'Banned Participants',
    String subtitle = 'Tap Unban to allow a participant to rejoin',
    int rows = 3,
    bool footer = true,
    bool sheet = false,
  }) : this.titleArg = $initArg('title', Arg.fixed(title), null)!,
       this.subtitleArg = $initArg('subtitle', Arg.fixed(subtitle), null)!,
       this.rowsArg = $initArg('rows', Arg.fixed(rows), null)!,
       this.footerArg = $initArg('footer', Arg.fixed(footer), null)!,
       this.sheetArg = $initArg('sheet', Arg.fixed(sheet), null)!;

  final Arg<String> titleArg;

  final Arg<String> subtitleArg;

  final Arg<int> rowsArg;

  final Arg<bool> footerArg;

  final Arg<bool> sheetArg;

  String get title => titleArg.value;

  String get subtitle => subtitleArg.value;

  int get rows => rowsArg.value;

  bool get footer => footerArg.value;

  bool get sheet => sheetArg.value;

  @override
  List<Arg?> get list => [titleArg, subtitleArg, rowsArg, footerArg, sheetArg];
}
