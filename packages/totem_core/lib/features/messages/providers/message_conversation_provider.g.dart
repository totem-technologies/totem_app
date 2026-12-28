// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'message_conversation_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(MessageConversation)
final messageConversationProvider = MessageConversationFamily._();

final class MessageConversationProvider
    extends
        $AsyncNotifierProvider<MessageConversation, ConversationSummarySchema> {
  MessageConversationProvider._({
    required MessageConversationFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'messageConversationProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$messageConversationHash();

  @override
  String toString() {
    return r'messageConversationProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  MessageConversation create() => MessageConversation();

  @override
  bool operator ==(Object other) {
    return other is MessageConversationProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$messageConversationHash() =>
    r'a4504a48862d8c742c04b98357559ec9ffd0ded5';

final class MessageConversationFamily extends $Family
    with
        $ClassFamilyOverride<
          MessageConversation,
          AsyncValue<ConversationSummarySchema>,
          ConversationSummarySchema,
          FutureOr<ConversationSummarySchema>,
          String
        > {
  MessageConversationFamily._()
    : super(
        retry: null,
        name: r'messageConversationProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  MessageConversationProvider call(String conversationId) =>
      MessageConversationProvider._(argument: conversationId, from: this);

  @override
  String toString() => r'messageConversationProvider';
}

abstract class _$MessageConversation
    extends $AsyncNotifier<ConversationSummarySchema> {
  late final _$args = ref.$arg as String;
  String get conversationId => _$args;

  FutureOr<ConversationSummarySchema> build(String conversationId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<
              AsyncValue<ConversationSummarySchema>,
              ConversationSummarySchema
            >;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<ConversationSummarySchema>,
                ConversationSummarySchema
              >,
              AsyncValue<ConversationSummarySchema>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
