// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'messages_split.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component = Component<MessagesSplitView, StoryArgs<MessagesSplitView>>;
typedef _Scenario = MessagesSplitViewScenario;
typedef _Defaults = MessagesSplitViewDefaults;
typedef _Story = MessagesSplitViewStory;
typedef _Args = MessagesSplitInputArgs;
final MessagesSplitViewComponent =
    Component<MessagesSplitView, StoryArgs<MessagesSplitView>>(
      name: component.name ?? 'MessagesSplitView',
      path: component.path ?? 'screens',
      docsBuilder: component.docsBuilder,
      docComment:
          r'''Widgetbook prototype: the Messages tab as a split view on wide tablets,
with the conversation list on the left and the open thread on the right,
following WhatsApp's layout structure in Totem's own style.

Meant to sit inside [MessagesTabShell], so the bottom tab bar stays.''',
      stories: [
        $Split..$generatedName = 'Split',
        $SplitNoneSelected..$generatedName = 'SplitNoneSelected',
      ],
    );
typedef MessagesSplitViewScenario =
    Scenario<MessagesSplitView, MessagesSplitInputArgs>;
typedef MessagesSplitViewDefaults =
    Defaults<MessagesSplitView, MessagesSplitInputArgs>;

class MessagesSplitViewStory
    extends Story<MessagesSplitView, MessagesSplitInputArgs> {
  MessagesSplitViewStory({
    super.name,
    super.designLink,
    SetupBuilder<MessagesSplitView, MessagesSplitInputArgs>? setup,
    super.modes,
    MessagesSplitInputArgs? args,
    StoryWidgetBuilder<MessagesSplitView, MessagesSplitInputArgs>? builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? MessagesSplitInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class MessagesSplitInputArgs extends StoryArgs<MessagesSplitView> {
  MessagesSplitInputArgs({Arg<bool>? conversationOpen})
    : this.conversationOpenArg = $initArg(
        'conversationOpen',
        conversationOpen,
        BoolArg(true),
      )!;

  MessagesSplitInputArgs.fixed({bool conversationOpen = true})
    : this.conversationOpenArg = $initArg(
        'conversationOpen',
        Arg.fixed(conversationOpen),
        null,
      )!;

  final Arg<bool> conversationOpenArg;

  bool get conversationOpen => conversationOpenArg.value;

  @override
  List<Arg?> get list => [conversationOpenArg];
}
