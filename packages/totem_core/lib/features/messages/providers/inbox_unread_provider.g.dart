// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'inbox_unread_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(InboxUnread)
final inboxUnreadProvider = InboxUnreadFamily._();

final class InboxUnreadProvider
    extends $NotifierProvider<InboxUnread, InboxState> {
  InboxUnreadProvider._({
    required InboxUnreadFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'inboxUnreadProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$inboxUnreadHash();

  @override
  String toString() {
    return r'inboxUnreadProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  InboxUnread create() => InboxUnread();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(InboxState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<InboxState>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is InboxUnreadProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$inboxUnreadHash() => r'123e7823345506fbeb1a864be9ba16e6c1b404c0';

final class InboxUnreadFamily extends $Family
    with
        $ClassFamilyOverride<
          InboxUnread,
          InboxState,
          InboxState,
          InboxState,
          String
        > {
  InboxUnreadFamily._()
    : super(
        retry: null,
        name: r'inboxUnreadProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  InboxUnreadProvider call(String accountSlug) =>
      InboxUnreadProvider._(argument: accountSlug, from: this);

  @override
  String toString() => r'inboxUnreadProvider';
}

abstract class _$InboxUnread extends $Notifier<InboxState> {
  late final _$args = ref.$arg as String;
  String get accountSlug => _$args;

  InboxState build(String accountSlug);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<InboxState, InboxState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<InboxState, InboxState>,
              InboxState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
