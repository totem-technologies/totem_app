// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'message_thread.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component = Component<ThreadScreen, StoryArgs<ThreadScreen>>;
typedef _Scenario = ThreadScreenScenario;
typedef _Defaults = ThreadScreenDefaults;
typedef _Story = ThreadScreenStory;
typedef _Args = ThreadScreenArgs;
final ThreadScreenComponent = Component<ThreadScreen, StoryArgs<ThreadScreen>>(
  name: component.name ?? 'ThreadScreen',
  path: component.path ?? 'screens',
  docsBuilder: component.docsBuilder,
  docComment: null,
  stories: [$Conversation..$generatedName = 'Conversation'],
);
typedef ThreadScreenScenario = Scenario<ThreadScreen, ThreadScreenArgs>;
typedef ThreadScreenDefaults = Defaults<ThreadScreen, ThreadScreenArgs>;

class ThreadScreenStory extends Story<ThreadScreen, ThreadScreenArgs> {
  ThreadScreenStory({
    super.name,
    super.designLink,
    SetupBuilder<ThreadScreen, ThreadScreenArgs>? setup,
    super.modes,
    required super.args,
    StoryWidgetBuilder<ThreadScreen, ThreadScreenArgs>? builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class ThreadScreenArgs extends StoryArgs<ThreadScreen> {
  ThreadScreenArgs({
    Arg<Key?>? key,
    Arg<String>? conversationId,
    required Arg<ConversationSummarySchema> conversation,
    Arg<bool>? showBackButton,
    Arg<bool>? showHeaderDivider,
  }) : this.keyArg = $initArg('key', key, null),
       this.conversationIdArg = $initArg(
         'conversationId',
         conversationId,
         StringArg(''),
       )!,
       this.conversationArg = $initArg('conversation', conversation, null)!,
       this.showBackButtonArg = $initArg(
         'showBackButton',
         showBackButton,
         BoolArg(true),
       )!,
       this.showHeaderDividerArg = $initArg(
         'showHeaderDivider',
         showHeaderDivider,
         BoolArg(false),
       )!;

  ThreadScreenArgs.fixed({
    Key? key,
    String conversationId = '',
    required ConversationSummarySchema conversation,
    bool showBackButton = true,
    bool showHeaderDivider = false,
  }) : this.keyArg = $initArg('key', key == null ? null : Arg.fixed(key), null),
       this.conversationIdArg = $initArg(
         'conversationId',
         Arg.fixed(conversationId),
         null,
       )!,
       this.conversationArg = $initArg(
         'conversation',
         Arg.fixed(conversation),
         null,
       )!,
       this.showBackButtonArg = $initArg(
         'showBackButton',
         Arg.fixed(showBackButton),
         null,
       )!,
       this.showHeaderDividerArg = $initArg(
         'showHeaderDivider',
         Arg.fixed(showHeaderDivider),
         null,
       )!;

  final Arg<Key?>? keyArg;

  final Arg<String> conversationIdArg;

  final Arg<ConversationSummarySchema> conversationArg;

  final Arg<bool> showBackButtonArg;

  final Arg<bool> showHeaderDividerArg;

  Key? get key => keyArg?.value;

  String get conversationId => conversationIdArg.value;

  ConversationSummarySchema get conversation => conversationArg.value;

  bool get showBackButton => showBackButtonArg.value;

  bool get showHeaderDivider => showHeaderDividerArg.value;

  @override
  List<Arg?> get list => [
    keyArg,
    conversationIdArg,
    conversationArg,
    showBackButtonArg,
    showHeaderDividerArg,
  ];
}
