// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'keeper_admission_panel.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<KeeperAdmissionPanel, StoryArgs<KeeperAdmissionPanel>>;
typedef _Scenario = KeeperAdmissionPanelScenario;
typedef _Defaults = KeeperAdmissionPanelDefaults;
typedef _Story = KeeperAdmissionPanelStory;
typedef _Args = KeeperAdmissionPanelInputArgs;
final KeeperAdmissionPanelComponent =
    Component<KeeperAdmissionPanel, StoryArgs<KeeperAdmissionPanel>>(
      name: component.name ?? 'KeeperAdmissionPanel',
      path: component.path ?? 'components/sessions',
      docsBuilder: component.docsBuilder,
      docComment:
          r'''The keeper's Waiting to join panel: the admission queue and recent
admission outcomes in a [SessionPanelScaffold].''',
      stories: [
        $Default..$generatedName = 'Default',
        $Empty..$generatedName = 'Empty',
        $Sheet..$generatedName = 'Sheet',
      ],
    );
typedef KeeperAdmissionPanelScenario =
    Scenario<KeeperAdmissionPanel, KeeperAdmissionPanelInputArgs>;
typedef KeeperAdmissionPanelDefaults =
    Defaults<KeeperAdmissionPanel, KeeperAdmissionPanelInputArgs>;

class KeeperAdmissionPanelStory
    extends Story<KeeperAdmissionPanel, KeeperAdmissionPanelInputArgs> {
  KeeperAdmissionPanelStory({
    super.name,
    super.designLink,
    SetupBuilder<KeeperAdmissionPanel, KeeperAdmissionPanelInputArgs>? setup,
    super.modes,
    KeeperAdmissionPanelInputArgs? args,
    StoryWidgetBuilder<KeeperAdmissionPanel, KeeperAdmissionPanelInputArgs>?
    builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? KeeperAdmissionPanelInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class KeeperAdmissionPanelInputArgs extends StoryArgs<KeeperAdmissionPanel> {
  KeeperAdmissionPanelInputArgs({
    Arg<int>? waiting,
    Arg<bool>? busy,
    Arg<bool>? sheet,
  }) : this.waitingArg = $initArg('waiting', waiting, IntArg(2))!,
       this.busyArg = $initArg('busy', busy, BoolArg(false))!,
       this.sheetArg = $initArg('sheet', sheet, BoolArg(false))!;

  KeeperAdmissionPanelInputArgs.fixed({
    int waiting = 2,
    bool busy = false,
    bool sheet = false,
  }) : this.waitingArg = $initArg('waiting', Arg.fixed(waiting), null)!,
       this.busyArg = $initArg('busy', Arg.fixed(busy), null)!,
       this.sheetArg = $initArg('sheet', Arg.fixed(sheet), null)!;

  final Arg<int> waitingArg;

  final Arg<bool> busyArg;

  final Arg<bool> sheetArg;

  int get waiting => waitingArg.value;

  bool get busy => busyArg.value;

  bool get sheet => sheetArg.value;

  @override
  List<Arg?> get list => [waitingArg, busyArg, sheetArg];
}
