// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'message_conversation_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(messageConversation)
final messageConversationProvider = MessageConversationFamily._();

final class MessageConversationProvider
    extends
        $FunctionalProvider<
          AsyncValue<ConversationSummarySchema>,
          ConversationSummarySchema,
          FutureOr<ConversationSummarySchema>
        >
    with
        $FutureModifier<ConversationSummarySchema>,
        $FutureProvider<ConversationSummarySchema> {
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
  $FutureProviderElement<ConversationSummarySchema> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ConversationSummarySchema> create(Ref ref) {
    final argument = this.argument as String;
    return messageConversation(ref, argument);
  }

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
    r'c1feb5cac2b269b39f1a0beffc645b792ab4e784';

final class MessageConversationFamily extends $Family
    with
        $FunctionalFamilyOverride<FutureOr<ConversationSummarySchema>, String> {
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
