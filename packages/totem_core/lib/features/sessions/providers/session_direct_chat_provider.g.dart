// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_direct_chat_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SessionDirectChat)
final sessionDirectChatProvider = SessionDirectChatFamily._();

final class SessionDirectChatProvider
    extends $NotifierProvider<SessionDirectChat, SessionDirectChatState> {
  SessionDirectChatProvider._({
    required SessionDirectChatFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'sessionDirectChatProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$sessionDirectChatHash();

  @override
  String toString() {
    return r'sessionDirectChatProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  SessionDirectChat create() => SessionDirectChat();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionDirectChatState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionDirectChatState>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SessionDirectChatProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$sessionDirectChatHash() => r'958403d6fbd3653cd6bccf4913ae452e0b5610d6';

final class SessionDirectChatFamily extends $Family
    with
        $ClassFamilyOverride<
          SessionDirectChat,
          SessionDirectChatState,
          SessionDirectChatState,
          SessionDirectChatState,
          String
        > {
  SessionDirectChatFamily._()
    : super(
        retry: null,
        name: r'sessionDirectChatProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  SessionDirectChatProvider call(String sessionSlug) =>
      SessionDirectChatProvider._(argument: sessionSlug, from: this);

  @override
  String toString() => r'sessionDirectChatProvider';
}

abstract class _$SessionDirectChat extends $Notifier<SessionDirectChatState> {
  late final _$args = ref.$arg as String;
  String get sessionSlug => _$args;

  SessionDirectChatState build(String sessionSlug);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<SessionDirectChatState, SessionDirectChatState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SessionDirectChatState, SessionDirectChatState>,
              SessionDirectChatState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
