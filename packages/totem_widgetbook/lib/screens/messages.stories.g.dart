// GENERATED CODE - DO NOT MODIFY BY HAND
// dart format width=80

// coverage:ignore-file
// ignore_for_file: type=lint
// ignore_for_file: unused_import, prefer_relative_imports, directives_ordering, unused_element, strict_raw_type

part of 'messages.stories.dart';

// **************************************************************************
// StoryGenerator
// **************************************************************************

typedef _Component = Component<MessagesScreen, StoryArgs<MessagesScreen>>;
typedef _Scenario = MessagesScreenScenario;
typedef _Defaults = MessagesScreenDefaults;
typedef _Story = MessagesScreenStory;
typedef _Args = MessagesInputArgs;
final MessagesScreenComponent =
    Component<MessagesScreen, StoryArgs<MessagesScreen>>(
      name: component.name ?? 'MessagesScreen',
      path: component.path ?? 'screens',
      docsBuilder: component.docsBuilder,
      docComment: null,
      stories: [
        $Inbox..$generatedName = 'Inbox',
        $InboxEmpty..$generatedName = 'InboxEmpty',
      ],
    );
typedef MessagesScreenScenario = Scenario<MessagesScreen, MessagesInputArgs>;
typedef MessagesScreenDefaults = Defaults<MessagesScreen, MessagesInputArgs>;

class MessagesScreenStory extends Story<MessagesScreen, MessagesInputArgs> {
  MessagesScreenStory({
    super.name,
    super.designLink,
    SetupBuilder<MessagesScreen, MessagesInputArgs>? setup,
    super.modes,
    MessagesInputArgs? args,
    StoryWidgetBuilder<MessagesScreen, MessagesInputArgs>? builder,
    super.scenarios,
    super.excludeFromTests,
  }) : super(
         args: args ?? MessagesInputArgs(),
         builder: builder ?? defaults.builder!,
         setup: setup ?? defaults.setup!,
       );
}

class MessagesInputArgs extends StoryArgs<MessagesScreen> {
  MessagesInputArgs({Arg<bool>? empty})
    : this.emptyArg = $initArg('empty', empty, BoolArg(false))!;

  MessagesInputArgs.fixed({bool empty = false})
    : this.emptyArg = $initArg('empty', Arg.fixed(empty), null)!;

  final Arg<bool> emptyArg;

  bool get empty => emptyArg.value;

  @override
  List<Arg?> get list => [emptyArg];
}
