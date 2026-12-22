// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'message_sync_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(MessageSync)
final messageSyncProvider = MessageSyncProvider._();

final class MessageSyncProvider extends $NotifierProvider<MessageSync, void> {
  MessageSyncProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'messageSyncProvider',
        isAutoDispose: false,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          MessageSyncProvider.$allTransitiveDependencies0,
          MessageSyncProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$messageSyncHash();

  @$internal
  @override
  MessageSync create() => MessageSync();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$messageSyncHash() => r'1bf15d0c06bfaf47109746ff420be58156bb8ad1';

abstract class _$MessageSync extends $Notifier<void> {
  void build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<void, void>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<void, void>,
              void,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
