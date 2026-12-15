// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'participant_reorder.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<ParticipantReorderWidget, StoryArgs<ParticipantReorderWidget>>;
typedef _Scenario = ParticipantReorderWidgetScenario;
typedef _Defaults = ParticipantReorderWidgetDefaults;
typedef _Story = ParticipantReorderWidgetStory;
typedef _Args = ParticipantReorderInputArgs;
final ParticipantReorderWidgetComponent =
    Component<ParticipantReorderWidget, StoryArgs<ParticipantReorderWidget>>(
      name: component.name ?? 'ParticipantReorderWidget',
      path: component.path ?? 'components/sessions',
      docsBuilder: component.docsBuilder,
      docComment: null,
      stories: [
        $Default..$generatedName = 'Default',
        $Sheet..$generatedName = 'Sheet',
      ],
    );
typedef ParticipantReorderWidgetScenario =
    Scenario<ParticipantReorderWidget, ParticipantReorderInputArgs>;
typedef ParticipantReorderWidgetDefaults =
    Defaults<ParticipantReorderWidget, ParticipantReorderInputArgs>;

class ParticipantReorderWidgetStory
    extends Story<ParticipantReorderWidget, ParticipantReorderInputArgs> {
  ParticipantReorderWidgetStory({
    super.name,
    super.designLink,
    SetupBuilder<ParticipantReorderWidget, ParticipantReorderInputArgs>? setup,
    super.modes,
    ParticipantReorderInputArgs? args,
    StoryWidgetBuilder<ParticipantReorderWidget, ParticipantReorderInputArgs>?
    builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? ParticipantReorderInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class ParticipantReorderInputArgs extends StoryArgs<ParticipantReorderWidget> {
  ParticipantReorderInputArgs({
    Arg<int>? participants,
    Arg<int>? speaking,
    Arg<bool>? sheet,
  }) : this.participantsArg = $initArg(
         'participants',
         participants,
         IntArg(5),
       )!,
       this.speakingArg = $initArg('speaking', speaking, IntArg(2))!,
       this.sheetArg = $initArg('sheet', sheet, BoolArg(false))!;

  ParticipantReorderInputArgs.fixed({
    int participants = 5,
    int speaking = 2,
    bool sheet = false,
  }) : this.participantsArg = $initArg(
         'participants',
         Arg.fixed(participants),
         null,
       )!,
       this.speakingArg = $initArg('speaking', Arg.fixed(speaking), null)!,
       this.sheetArg = $initArg('sheet', Arg.fixed(sheet), null)!;

  final Arg<int> participantsArg;

  final Arg<int> speakingArg;

  final Arg<bool> sheetArg;

  int get participants => participantsArg.value;

  int get speaking => speakingArg.value;

  bool get sheet => sheetArg.value;

  @override
  List<Arg?> get list => [participantsArg, speakingArg, sheetArg];
}
