// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'session_prompts_modal.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component =
    Component<SessionPromptsModal, StoryArgs<SessionPromptsModal>>;
typedef _Scenario = SessionPromptsModalScenario;
typedef _Defaults = SessionPromptsModalDefaults;
typedef _Story = SessionPromptsModalStory;
typedef _Args = SessionPromptsInputArgs;
final SessionPromptsModalComponent =
    Component<SessionPromptsModal, StoryArgs<SessionPromptsModal>>(
      name: component.name ?? 'SessionPromptsModal',
      path: component.path ?? 'components/sessions',
      docsBuilder: component.docsBuilder,
      docComment: null,
      stories: [
        $Default..$generatedName = 'Default',
        $Empty..$generatedName = 'Empty',
        $Loading..$generatedName = 'Loading',
        $Sheet..$generatedName = 'Sheet',
      ],
    );
typedef SessionPromptsModalScenario =
    Scenario<SessionPromptsModal, SessionPromptsInputArgs>;
typedef SessionPromptsModalDefaults =
    Defaults<SessionPromptsModal, SessionPromptsInputArgs>;

class SessionPromptsModalStory
    extends Story<SessionPromptsModal, SessionPromptsInputArgs> {
  SessionPromptsModalStory({
    super.name,
    super.designLink,
    SetupBuilder<SessionPromptsModal, SessionPromptsInputArgs>? setup,
    super.modes,
    SessionPromptsInputArgs? args,
    StoryWidgetBuilder<SessionPromptsModal, SessionPromptsInputArgs>? builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? SessionPromptsInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class SessionPromptsInputArgs extends StoryArgs<SessionPromptsModal> {
  SessionPromptsInputArgs({
    Arg<SessionPromptsVariant>? variant,
    Arg<bool>? sheet,
  }) : this.variantArg = $initArg(
         'variant',
         variant,
         EnumArg<SessionPromptsVariant>(
           SessionPromptsVariant.prompts,
           values: SessionPromptsVariant.values,
         ),
       )!,
       this.sheetArg = $initArg('sheet', sheet, BoolArg(false))!;

  SessionPromptsInputArgs.fixed({
    SessionPromptsVariant variant = SessionPromptsVariant.prompts,
    bool sheet = false,
  }) : this.variantArg = $initArg('variant', Arg.fixed(variant), null)!,
       this.sheetArg = $initArg('sheet', Arg.fixed(sheet), null)!;

  final Arg<SessionPromptsVariant> variantArg;

  final Arg<bool> sheetArg;

  SessionPromptsVariant get variant => variantArg.value;

  bool get sheet => sheetArg.value;

  @override
  List<Arg?> get list => [variantArg, sheetArg];
}
