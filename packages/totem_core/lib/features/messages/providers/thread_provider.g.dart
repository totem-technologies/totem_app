// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'thread_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(ThreadNotifier)
final threadProvider = ThreadNotifierFamily._();

final class ThreadNotifierProvider
    extends $AsyncNotifierProvider<ThreadNotifier, List<MessageSchema>> {
  ThreadNotifierProvider._({
    required ThreadNotifierFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'threadProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$threadNotifierHash();

  @override
  String toString() {
    return r'threadProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  ThreadNotifier create() => ThreadNotifier();

  @override
  bool operator ==(Object other) {
    return other is ThreadNotifierProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$threadNotifierHash() => r'65e90ef2afe066bc83d97664d1f745fe6eddf489';

final class ThreadNotifierFamily extends $Family
    with
        $ClassFamilyOverride<
          ThreadNotifier,
          AsyncValue<List<MessageSchema>>,
          List<MessageSchema>,
          FutureOr<List<MessageSchema>>,
          String
        > {
  ThreadNotifierFamily._()
    : super(
        retry: null,
        name: r'threadProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  ThreadNotifierProvider call(String conversationId) =>
      ThreadNotifierProvider._(argument: conversationId, from: this);

  @override
  String toString() => r'threadProvider';
}

abstract class _$ThreadNotifier extends $AsyncNotifier<List<MessageSchema>> {
  late final _$args = ref.$arg as String;
  String get conversationId => _$args;

  FutureOr<List<MessageSchema>> build(String conversationId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<AsyncValue<List<MessageSchema>>, List<MessageSchema>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<List<MessageSchema>>, List<MessageSchema>>,
              AsyncValue<List<MessageSchema>>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
