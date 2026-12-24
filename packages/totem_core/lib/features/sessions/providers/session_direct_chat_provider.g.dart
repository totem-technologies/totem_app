// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_direct_chat_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SessionDirectChat)
final sessionDirectChatProvider = SessionDirectChatProvider._();

final class SessionDirectChatProvider
    extends $NotifierProvider<SessionDirectChat, SessionDirectChatState> {
  SessionDirectChatProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionDirectChatProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionDirectChatHash();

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
}

String _$sessionDirectChatHash() => r'9f380cb3628d6dcf0c132ae2092c50c6ddbfafc1';

abstract class _$SessionDirectChat extends $Notifier<SessionDirectChatState> {
  SessionDirectChatState build();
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
    return element.handleCreate(ref, build);
  }
}
