// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'conversations_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(conversations)
final conversationsProvider = ConversationsProvider._();

final class ConversationsProvider
    extends
        $FunctionalProvider<
          List<ConversationSummarySchema>,
          List<ConversationSummarySchema>,
          List<ConversationSummarySchema>
        >
    with $Provider<List<ConversationSummarySchema>> {
  ConversationsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'conversationsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$conversationsHash();

  @$internal
  @override
  $ProviderElement<List<ConversationSummarySchema>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  List<ConversationSummarySchema> create(Ref ref) {
    return conversations(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<ConversationSummarySchema> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<ConversationSummarySchema>>(
        value,
      ),
    );
  }
}

String _$conversationsHash() => r'a48d14853ffb158aa87a37b242fbb33cb14ee16f';
