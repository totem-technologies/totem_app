// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_chat_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Read-only projection; messages live only in SessionChatService.

@ProviderFor(sessionChatMessages)
final sessionChatMessagesProvider = SessionChatMessagesFamily._();

/// Read-only projection; messages live only in SessionChatService.

final class SessionChatMessagesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<SessionChatMessage>>,
          List<SessionChatMessage>,
          Stream<List<SessionChatMessage>>
        >
    with
        $FutureModifier<List<SessionChatMessage>>,
        $StreamProvider<List<SessionChatMessage>> {
  /// Read-only projection; messages live only in SessionChatService.
  SessionChatMessagesProvider._({
    required SessionChatMessagesFamily super.from,
    required SessionController super.argument,
  }) : super(
         retry: null,
         name: r'sessionChatMessagesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$sessionChatMessagesHash();

  @override
  String toString() {
    return r'sessionChatMessagesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<SessionChatMessage>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<SessionChatMessage>> create(Ref ref) {
    final argument = this.argument as SessionController;
    return sessionChatMessages(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is SessionChatMessagesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$sessionChatMessagesHash() =>
    r'5945ea39b8827c1654d850a401e8cd819f10ceb5';

/// Read-only projection; messages live only in SessionChatService.

final class SessionChatMessagesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          Stream<List<SessionChatMessage>>,
          SessionController
        > {
  SessionChatMessagesFamily._()
    : super(
        retry: null,
        name: r'sessionChatMessagesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Read-only projection; messages live only in SessionChatService.

  SessionChatMessagesProvider call(SessionController session) =>
      SessionChatMessagesProvider._(argument: session, from: this);

  @override
  String toString() => r'sessionChatMessagesProvider';
}

/// Unread thread snapshots from the chat service owned by [session].

@ProviderFor(sessionChatUnreadSnapshots)
final sessionChatUnreadSnapshotsProvider = SessionChatUnreadSnapshotsFamily._();

/// Unread thread snapshots from the chat service owned by [session].

final class SessionChatUnreadSnapshotsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<String?>>,
          List<String?>,
          Stream<List<String?>>
        >
    with $FutureModifier<List<String?>>, $StreamProvider<List<String?>> {
  /// Unread thread snapshots from the chat service owned by [session].
  SessionChatUnreadSnapshotsProvider._({
    required SessionChatUnreadSnapshotsFamily super.from,
    required SessionController super.argument,
  }) : super(
         retry: null,
         name: r'sessionChatUnreadSnapshotsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$sessionChatUnreadSnapshotsHash();

  @override
  String toString() {
    return r'sessionChatUnreadSnapshotsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $StreamProviderElement<List<String?>> $createElement(
    $ProviderPointer pointer,
  ) => $StreamProviderElement(pointer);

  @override
  Stream<List<String?>> create(Ref ref) {
    final argument = this.argument as SessionController;
    return sessionChatUnreadSnapshots(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is SessionChatUnreadSnapshotsProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$sessionChatUnreadSnapshotsHash() =>
    r'f0e305433b84995f5ee9c8f8be59bccd7a1cb81f';

/// Unread thread snapshots from the chat service owned by [session].

final class SessionChatUnreadSnapshotsFamily extends $Family
    with $FunctionalFamilyOverride<Stream<List<String?>>, SessionController> {
  SessionChatUnreadSnapshotsFamily._()
    : super(
        retry: null,
        name: r'sessionChatUnreadSnapshotsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Unread thread snapshots from the chat service owned by [session].

  SessionChatUnreadSnapshotsProvider call(SessionController session) =>
      SessionChatUnreadSnapshotsProvider._(argument: session, from: this);

  @override
  String toString() => r'sessionChatUnreadSnapshotsProvider';
}
