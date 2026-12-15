// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'session_chat_panel.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component = Component<SessionChatPanel, StoryArgs<SessionChatPanel>>;
typedef _Scenario = SessionChatPanelScenario;
typedef _Defaults = SessionChatPanelDefaults;
typedef _Story = SessionChatPanelStory;
typedef _Args = SessionChatPanelInputArgs;
final SessionChatPanelComponent =
    Component<SessionChatPanel, StoryArgs<SessionChatPanel>>(
      name: component.name ?? 'SessionChatPanel',
      path: component.path ?? 'components/sessions',
      docsBuilder: component.docsBuilder,
      docComment:
          r'''In-call chat panel used as a phone sheet, tablet dialog, or docked sidebar.''',
      stories: [
        $Default..$generatedName = 'Default',
        $Participant..$generatedName = 'Participant',
        $Sheet..$generatedName = 'Sheet',
        $ParticipantEveryone..$generatedName = 'ParticipantEveryone',
        $ParticipantKeeperThread..$generatedName = 'ParticipantKeeperThread',
        $KeeperPrivateThread..$generatedName = 'KeeperPrivateThread',
      ],
    );
typedef SessionChatPanelScenario =
    Scenario<SessionChatPanel, SessionChatPanelInputArgs>;
typedef SessionChatPanelDefaults =
    Defaults<SessionChatPanel, SessionChatPanelInputArgs>;

class SessionChatPanelStory
    extends Story<SessionChatPanel, SessionChatPanelInputArgs> {
  SessionChatPanelStory({
    super.name,
    super.designLink,
    SetupBuilder<SessionChatPanel, SessionChatPanelInputArgs>? setup,
    super.modes,
    SessionChatPanelInputArgs? args,
    StoryWidgetBuilder<SessionChatPanel, SessionChatPanelInputArgs>? builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? SessionChatPanelInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class SessionChatPanelInputArgs extends StoryArgs<SessionChatPanel> {
  SessionChatPanelInputArgs({
    Arg<bool>? keeper,
    Arg<bool>? sheet,
    Arg<bool>? privateThread,
    Arg<String>? keeperName,
    Arg<String>? participantName,
  }) : this.keeperArg = $initArg('keeper', keeper, BoolArg(true))!,
       this.sheetArg = $initArg('sheet', sheet, BoolArg(false))!,
       this.privateThreadArg = $initArg(
         'privateThread',
         privateThread,
         BoolArg(false),
       )!,
       this.keeperNameArg = $initArg(
         'keeperName',
         keeperName,
         StringArg('Daisy Mccoy'),
       )!,
       this.participantNameArg = $initArg(
         'participantName',
         participantName,
         StringArg('Amara Okafor'),
       )!;

  SessionChatPanelInputArgs.fixed({
    bool keeper = true,
    bool sheet = false,
    bool privateThread = false,
    String keeperName = 'Daisy Mccoy',
    String participantName = 'Amara Okafor',
  }) : this.keeperArg = $initArg('keeper', Arg.fixed(keeper), null)!,
       this.sheetArg = $initArg('sheet', Arg.fixed(sheet), null)!,
       this.privateThreadArg = $initArg(
         'privateThread',
         Arg.fixed(privateThread),
         null,
       )!,
       this.keeperNameArg = $initArg(
         'keeperName',
         Arg.fixed(keeperName),
         null,
       )!,
       this.participantNameArg = $initArg(
         'participantName',
         Arg.fixed(participantName),
         null,
       )!;

  final Arg<bool> keeperArg;

  final Arg<bool> sheetArg;

  final Arg<bool> privateThreadArg;

  final Arg<String> keeperNameArg;

  final Arg<String> participantNameArg;

  bool get keeper => keeperArg.value;

  bool get sheet => sheetArg.value;

  bool get privateThread => privateThreadArg.value;

  String get keeperName => keeperNameArg.value;

  String get participantName => participantNameArg.value;

  @override
  List<Arg?> get list => [
    keeperArg,
    sheetArg,
    privateThreadArg,
    keeperNameArg,
    participantNameArg,
  ];
}
