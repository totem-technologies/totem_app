// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(roomState)
final roomStateProvider = RoomStateFamily._();

final class RoomStateProvider
    extends
        $FunctionalProvider<
          AsyncValue<RoomState>,
          RoomState,
          FutureOr<RoomState>
        >
    with $FutureModifier<RoomState>, $FutureProvider<RoomState> {
  RoomStateProvider._({
    required RoomStateFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'roomStateProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$roomStateHash();

  @override
  String toString() {
    return r'roomStateProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<RoomState> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<RoomState> create(Ref ref) {
    final argument = this.argument as String;
    return roomState(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is RoomStateProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$roomStateHash() => r'0c0b6e3b902300be818fd001e45a1a55eee62e43';

final class RoomStateFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<RoomState>, String> {
  RoomStateFamily._()
    : super(
        retry: null,
        name: r'roomStateProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  RoomStateProvider call(String sessionSlug) =>
      RoomStateProvider._(argument: sessionSlug, from: this);

  @override
  String toString() => r'roomStateProvider';
}

@ProviderFor(sessionRepository)
final sessionRepositoryProvider = SessionRepositoryProvider._();

final class SessionRepositoryProvider
    extends
        $FunctionalProvider<
          SessionRepository,
          SessionRepository,
          SessionRepository
        >
    with $Provider<SessionRepository> {
  SessionRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionRepositoryHash();

  @$internal
  @override
  $ProviderElement<SessionRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionRepository create(Ref ref) {
    return sessionRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionRepository>(value),
    );
  }
}

String _$sessionRepositoryHash() => r'06921b246746565c8b1b20e8a33a8a7215b55671';
