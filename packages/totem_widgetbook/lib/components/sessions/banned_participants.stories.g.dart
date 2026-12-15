// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'banned_participants.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<BannedParticipants, StoryArgs<BannedParticipants>>;
typedef _Scenario = BannedParticipantsScenario;
typedef _Defaults = BannedParticipantsDefaults;
typedef _Story = BannedParticipantsStory;
typedef _Args = BannedParticipantsInputArgs;
final BannedParticipantsComponent =
    Component<BannedParticipants, StoryArgs<BannedParticipants>>(
      name: component.name ?? 'BannedParticipants',
      path: component.path ?? 'components/sessions',
      docsBuilder: component.docsBuilder,
      docComment:
          r'''Lists banned participants and lets the keeper unban them.''',
      stories: [
        $Default..$generatedName = 'Default',
        $Empty..$generatedName = 'Empty',
        $Sheet..$generatedName = 'Sheet',
      ],
    );
typedef BannedParticipantsScenario =
    Scenario<BannedParticipants, BannedParticipantsInputArgs>;
typedef BannedParticipantsDefaults =
    Defaults<BannedParticipants, BannedParticipantsInputArgs>;

class BannedParticipantsStory
    extends Story<BannedParticipants, BannedParticipantsInputArgs> {
  BannedParticipantsStory({
    super.name,
    super.designLink,
    SetupBuilder<BannedParticipants, BannedParticipantsInputArgs>? setup,
    super.modes,
    BannedParticipantsInputArgs? args,
    StoryWidgetBuilder<BannedParticipants, BannedParticipantsInputArgs>?
    builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? BannedParticipantsInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class BannedParticipantsInputArgs extends StoryArgs<BannedParticipants> {
  BannedParticipantsInputArgs({Arg<int>? banned, Arg<bool>? sheet})
    : this.bannedArg = $initArg('banned', banned, IntArg(3))!,
      this.sheetArg = $initArg('sheet', sheet, BoolArg(false))!;

  BannedParticipantsInputArgs.fixed({int banned = 3, bool sheet = false})
    : this.bannedArg = $initArg('banned', Arg.fixed(banned), null)!,
      this.sheetArg = $initArg('sheet', Arg.fixed(sheet), null)!;

  final Arg<int> bannedArg;

  final Arg<bool> sheetArg;

  int get banned => bannedArg.value;

  bool get sheet => sheetArg.value;

  @override
  List<Arg?> get list => [bannedArg, sheetArg];
}
