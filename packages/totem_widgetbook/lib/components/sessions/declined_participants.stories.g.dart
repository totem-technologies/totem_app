// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'declined_participants.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<DeclinedParticipants, StoryArgs<DeclinedParticipants>>;
typedef _Scenario = DeclinedParticipantsScenario;
typedef _Defaults = DeclinedParticipantsDefaults;
typedef _Story = DeclinedParticipantsStory;
typedef _Args = DeclinedParticipantsInputArgs;
final DeclinedParticipantsComponent =
    Component<DeclinedParticipants, StoryArgs<DeclinedParticipants>>(
      name: component.name ?? 'DeclinedParticipants',
      path: component.path ?? 'components/sessions',
      docsBuilder: component.docsBuilder,
      docComment:
          r'''Lists participants the keeper declined permanently and lets the keeper
allow them to request again.''',
      stories: [
        $Default..$generatedName = 'Default',
        $Empty..$generatedName = 'Empty',
        $Sheet..$generatedName = 'Sheet',
      ],
    );
typedef DeclinedParticipantsScenario =
    Scenario<DeclinedParticipants, DeclinedParticipantsInputArgs>;
typedef DeclinedParticipantsDefaults =
    Defaults<DeclinedParticipants, DeclinedParticipantsInputArgs>;

class DeclinedParticipantsStory
    extends Story<DeclinedParticipants, DeclinedParticipantsInputArgs> {
  DeclinedParticipantsStory({
    super.name,
    super.designLink,
    SetupBuilder<DeclinedParticipants, DeclinedParticipantsInputArgs>? setup,
    super.modes,
    DeclinedParticipantsInputArgs? args,
    StoryWidgetBuilder<DeclinedParticipants, DeclinedParticipantsInputArgs>?
    builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? DeclinedParticipantsInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class DeclinedParticipantsInputArgs extends StoryArgs<DeclinedParticipants> {
  DeclinedParticipantsInputArgs({Arg<int>? declined, Arg<bool>? sheet})
    : this.declinedArg = $initArg('declined', declined, IntArg(2))!,
      this.sheetArg = $initArg('sheet', sheet, BoolArg(false))!;

  DeclinedParticipantsInputArgs.fixed({int declined = 2, bool sheet = false})
    : this.declinedArg = $initArg('declined', Arg.fixed(declined), null)!,
      this.sheetArg = $initArg('sheet', Arg.fixed(sheet), null)!;

  final Arg<int> declinedArg;

  final Arg<bool> sheetArg;

  int get declined => declinedArg.value;

  bool get sheet => sheetArg.value;

  @override
  List<Arg?> get list => [declinedArg, sheetArg];
}
