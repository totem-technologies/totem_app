// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_scope_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(sessionParticipantKeys)
final sessionParticipantKeysProvider = SessionParticipantKeysProvider._();

final class SessionParticipantKeysProvider
    extends
        $FunctionalProvider<
          SessionParticipantKeys,
          SessionParticipantKeys,
          SessionParticipantKeys
        >
    with $Provider<SessionParticipantKeys> {
  SessionParticipantKeysProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionParticipantKeysProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionParticipantKeysHash();

  @$internal
  @override
  $ProviderElement<SessionParticipantKeys> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionParticipantKeys create(Ref ref) {
    return sessionParticipantKeys(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionParticipantKeys value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionParticipantKeys>(value),
    );
  }
}

String _$sessionParticipantKeysHash() =>
    r'a60517fafb6dbdc95fbdce1da4134d007ebae239';

/// Provider that will be overridden at room scope.
/// Returns the current session options for the active room.

@ProviderFor(sessionScope)
final sessionScopeProvider = SessionScopeProvider._();

/// Provider that will be overridden at room scope.
/// Returns the current session options for the active room.

final class SessionScopeProvider
    extends
        $FunctionalProvider<SessionOptions?, SessionOptions?, SessionOptions?>
    with $Provider<SessionOptions?> {
  /// Provider that will be overridden at room scope.
  /// Returns the current session options for the active room.
  SessionScopeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionScopeProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionScopeHash();

  @$internal
  @override
  $ProviderElement<SessionOptions?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SessionOptions? create(Ref ref) {
    return sessionScope(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionOptions? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionOptions?>(value),
    );
  }
}

String _$sessionScopeHash() => r'efa9c68198a4616b78f64e225a4149d1a9d49e7c';

/// Convenience provider to get the current session notifier.

@ProviderFor(currentSession)
final currentSessionProvider = CurrentSessionProvider._();

/// Convenience provider to get the current session notifier.

final class CurrentSessionProvider
    extends
        $FunctionalProvider<
          SessionController?,
          SessionController?,
          SessionController?
        >
    with $Provider<SessionController?> {
  /// Convenience provider to get the current session notifier.
  CurrentSessionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentSessionProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionScopeProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          CurrentSessionProvider.$allTransitiveDependencies0,
        ],
      );

  static final $allTransitiveDependencies0 = sessionScopeProvider;

  @override
  String debugGetCreateSourceHash() => _$currentSessionHash();

  @$internal
  @override
  $ProviderElement<SessionController?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionController? create(Ref ref) {
    return currentSession(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionController? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionController?>(value),
    );
  }
}

String _$currentSessionHash() => r'c8ae210045352ef458adf80cc2f978b4059535cb';

/// Convenience provider to get the current session state.

@ProviderFor(currentSessionState)
final currentSessionStateProvider = CurrentSessionStateProvider._();

/// Convenience provider to get the current session state.

final class CurrentSessionStateProvider
    extends
        $FunctionalProvider<
          SessionRoomState?,
          SessionRoomState?,
          SessionRoomState?
        >
    with $Provider<SessionRoomState?> {
  /// Convenience provider to get the current session state.
  CurrentSessionStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentSessionStateProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionScopeProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          CurrentSessionStateProvider.$allTransitiveDependencies0,
        ],
      );

  static final $allTransitiveDependencies0 = sessionScopeProvider;

  @override
  String debugGetCreateSourceHash() => _$currentSessionStateHash();

  @$internal
  @override
  $ProviderElement<SessionRoomState?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionRoomState? create(Ref ref) {
    return currentSessionState(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionRoomState? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionRoomState?>(value),
    );
  }
}

String _$currentSessionStateHash() =>
    r'1d34a46c72f69f4787351561fbe8d56ed0be095f';

@ProviderFor(currentSessionRuntime)
final currentSessionRuntimeProvider = CurrentSessionRuntimeProvider._();

final class CurrentSessionRuntimeProvider
    extends
        $FunctionalProvider<SessionRuntime?, SessionRuntime?, SessionRuntime?>
    with $Provider<SessionRuntime?> {
  CurrentSessionRuntimeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentSessionRuntimeProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          currentSessionProvider,
          currentSessionStateProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>[
          CurrentSessionRuntimeProvider.$allTransitiveDependencies0,
          CurrentSessionRuntimeProvider.$allTransitiveDependencies1,
          CurrentSessionRuntimeProvider.$allTransitiveDependencies2,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 = currentSessionStateProvider;

  @override
  String debugGetCreateSourceHash() => _$currentSessionRuntimeHash();

  @$internal
  @override
  $ProviderElement<SessionRuntime?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SessionRuntime? create(Ref ref) {
    return currentSessionRuntime(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionRuntime? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionRuntime?>(value),
    );
  }
}

String _$currentSessionRuntimeHash() =>
    r'64dd854d5f5a1f3624da6a21feb40d413afd988a';

/// The connection state of the current session.

@ProviderFor(connectionState)
final connectionStateProvider = ConnectionStateProvider._();

/// The connection state of the current session.

final class ConnectionStateProvider
    extends
        $FunctionalProvider<
          RoomConnectionState,
          RoomConnectionState,
          RoomConnectionState
        >
    with $Provider<RoomConnectionState> {
  /// The connection state of the current session.
  ConnectionStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectionStateProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          ConnectionStateProvider.$allTransitiveDependencies0,
          ConnectionStateProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$connectionStateHash();

  @$internal
  @override
  $ProviderElement<RoomConnectionState> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  RoomConnectionState create(Ref ref) {
    return connectionState(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RoomConnectionState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RoomConnectionState>(value),
    );
  }
}

String _$connectionStateHash() => r'e7120f187e1bb2c3ff534cf045c17ee3b355e6a3';

/// Whether LiveKit is recovering a dropped connection for the current session.

@ProviderFor(isSessionReconnecting)
final isSessionReconnectingProvider = IsSessionReconnectingProvider._();

/// Whether LiveKit is recovering a dropped connection for the current session.

final class IsSessionReconnectingProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether LiveKit is recovering a dropped connection for the current session.
  IsSessionReconnectingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'isSessionReconnectingProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          IsSessionReconnectingProvider.$allTransitiveDependencies0,
          IsSessionReconnectingProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$isSessionReconnectingHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return isSessionReconnecting(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$isSessionReconnectingHash() =>
    r'dfaedbf9168e56d62321b317565ad8d47ca389a5';

/// The high-level lifecycle phase for the current session.

@ProviderFor(sessionPhase)
final sessionPhaseProvider = SessionPhaseProvider._();

/// The high-level lifecycle phase for the current session.

final class SessionPhaseProvider
    extends $FunctionalProvider<SessionPhase, SessionPhase, SessionPhase>
    with $Provider<SessionPhase> {
  /// The high-level lifecycle phase for the current session.
  SessionPhaseProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionPhaseProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          SessionPhaseProvider.$allTransitiveDependencies0,
          SessionPhaseProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$sessionPhaseHash();

  @$internal
  @override
  $ProviderElement<SessionPhase> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  SessionPhase create(Ref ref) {
    return sessionPhase(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionPhase value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionPhase>(value),
    );
  }
}

String _$sessionPhaseHash() => r'c4c9982f96bd35dbe119ce4d10c5398ec24a4426';

/// The current session error, if any.

@ProviderFor(sessionError)
final sessionErrorProvider = SessionErrorProvider._();

/// The current session error, if any.

final class SessionErrorProvider
    extends $FunctionalProvider<RoomError?, RoomError?, RoomError?>
    with $Provider<RoomError?> {
  /// The current session error, if any.
  SessionErrorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionErrorProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          SessionErrorProvider.$allTransitiveDependencies0,
          SessionErrorProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$sessionErrorHash();

  @$internal
  @override
  $ProviderElement<RoomError?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RoomError? create(Ref ref) {
    return sessionError(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RoomError? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RoomError?>(value),
    );
  }
}

String _$sessionErrorHash() => r'5375e24cbec1705f70990ddbcb121016e09701b5';

/// The current session status (waiting, started, ended).

@ProviderFor(roomStatus)
final roomStatusProvider = RoomStatusProvider._();

/// The current session status (waiting, started, ended).

final class RoomStatusProvider
    extends $FunctionalProvider<RoomStatus, RoomStatus, RoomStatus>
    with $Provider<RoomStatus> {
  /// The current session status (waiting, started, ended).
  RoomStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'roomStatusProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          RoomStatusProvider.$allTransitiveDependencies0,
          RoomStatusProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$roomStatusHash();

  @$internal
  @override
  $ProviderElement<RoomStatus> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RoomStatus create(Ref ref) {
    return roomStatus(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RoomStatus value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RoomStatus>(value),
    );
  }
}

String _$roomStatusHash() => r'2d319a778320a8982f1a45cd592f749e43d3919d';

/// The current totem status (none, accepted, passing).

@ProviderFor(turnState)
final turnStateProvider = TurnStateProvider._();

/// The current totem status (none, accepted, passing).

final class TurnStateProvider
    extends $FunctionalProvider<TurnState, TurnState, TurnState>
    with $Provider<TurnState> {
  /// The current totem status (none, accepted, passing).
  TurnStateProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'turnStateProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          TurnStateProvider.$allTransitiveDependencies0,
          TurnStateProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$turnStateHash();

  @$internal
  @override
  $ProviderElement<TurnState> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  TurnState create(Ref ref) {
    return turnState(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(TurnState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<TurnState>(value),
    );
  }
}

String _$turnStateHash() => r'2681884a14fea31b39e8e90e59ff498adad7720e';

@ProviderFor(localParticipantIdentity)
final localParticipantIdentityProvider = LocalParticipantIdentityProvider._();

final class LocalParticipantIdentityProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  LocalParticipantIdentityProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localParticipantIdentityProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          currentSessionProvider,
          connectionStateProvider,
          currentSessionRuntimeProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          LocalParticipantIdentityProvider.$allTransitiveDependencies0,
          LocalParticipantIdentityProvider.$allTransitiveDependencies1,
          LocalParticipantIdentityProvider.$allTransitiveDependencies2,
          LocalParticipantIdentityProvider.$allTransitiveDependencies3,
          LocalParticipantIdentityProvider.$allTransitiveDependencies4,
        },
      );

  static final $allTransitiveDependencies0 = currentSessionProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 = connectionStateProvider;
  static final $allTransitiveDependencies3 =
      ConnectionStateProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies4 = currentSessionRuntimeProvider;

  @override
  String debugGetCreateSourceHash() => _$localParticipantIdentityHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return localParticipantIdentity(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$localParticipantIdentityHash() =>
    r'1a134bac7072152748abed9eeb8875daf1b1bda7';

@ProviderFor(resolveCurrentScreen)
final resolveCurrentScreenProvider = ResolveCurrentScreenProvider._();

final class ResolveCurrentScreenProvider
    extends $FunctionalProvider<RoomScreen?, RoomScreen?, RoomScreen?>
    with $Provider<RoomScreen?> {
  ResolveCurrentScreenProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'resolveCurrentScreenProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          currentSessionStateProvider,
          localParticipantIdentityProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          ResolveCurrentScreenProvider.$allTransitiveDependencies0,
          ResolveCurrentScreenProvider.$allTransitiveDependencies1,
          ResolveCurrentScreenProvider.$allTransitiveDependencies2,
          ResolveCurrentScreenProvider.$allTransitiveDependencies3,
          ResolveCurrentScreenProvider.$allTransitiveDependencies4,
          ResolveCurrentScreenProvider.$allTransitiveDependencies5,
        },
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 = localParticipantIdentityProvider;
  static final $allTransitiveDependencies3 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies4 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies5 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies4;

  @override
  String debugGetCreateSourceHash() => _$resolveCurrentScreenHash();

  @$internal
  @override
  $ProviderElement<RoomScreen?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  RoomScreen? create(Ref ref) {
    return resolveCurrentScreen(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RoomScreen? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RoomScreen?>(value),
    );
  }
}

String _$resolveCurrentScreenHash() =>
    r'19618a6f7fc74e6783f0e95d937321d23edc37c0';

/// Read-only presentation projection of the session admission roster.
///
/// Before a client receives a roster, only the room state's keeper is visible.
/// The Keeper remains visible while authoritative recovery is unavailable.

@ProviderFor(AdmittedSessionParticipantIdentities)
final admittedSessionParticipantIdentitiesProvider =
    AdmittedSessionParticipantIdentitiesProvider._();

/// Read-only presentation projection of the session admission roster.
///
/// Before a client receives a roster, only the room state's keeper is visible.
/// The Keeper remains visible while authoritative recovery is unavailable.
final class AdmittedSessionParticipantIdentitiesProvider
    extends
        $NotifierProvider<AdmittedSessionParticipantIdentities, Set<String>> {
  /// Read-only presentation projection of the session admission roster.
  ///
  /// Before a client receives a roster, only the room state's keeper is visible.
  /// The Keeper remains visible while authoritative recovery is unavailable.
  AdmittedSessionParticipantIdentitiesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'admittedSessionParticipantIdentitiesProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          sessionScopeProvider,
          keeperIdentityProvider,
          currentSessionProvider,
          currentSessionRuntimeProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          AdmittedSessionParticipantIdentitiesProvider
              .$allTransitiveDependencies0,
          AdmittedSessionParticipantIdentitiesProvider
              .$allTransitiveDependencies1,
          AdmittedSessionParticipantIdentitiesProvider
              .$allTransitiveDependencies2,
          AdmittedSessionParticipantIdentitiesProvider
              .$allTransitiveDependencies3,
          AdmittedSessionParticipantIdentitiesProvider
              .$allTransitiveDependencies4,
        },
      );

  static final $allTransitiveDependencies0 = sessionScopeProvider;
  static final $allTransitiveDependencies1 = keeperIdentityProvider;
  static final $allTransitiveDependencies2 =
      KeeperIdentityProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies3 = currentSessionProvider;
  static final $allTransitiveDependencies4 = currentSessionRuntimeProvider;

  @override
  String debugGetCreateSourceHash() =>
      _$admittedSessionParticipantIdentitiesHash();

  @$internal
  @override
  AdmittedSessionParticipantIdentities create() =>
      AdmittedSessionParticipantIdentities();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<String> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<String>>(value),
    );
  }
}

String _$admittedSessionParticipantIdentitiesHash() =>
    r'abb9f2e3b8f7f79020e29951c1c2e8c5acc898ca';

/// Read-only presentation projection of the session admission roster.
///
/// Before a client receives a roster, only the room state's keeper is visible.
/// The Keeper remains visible while authoritative recovery is unavailable.

abstract class _$AdmittedSessionParticipantIdentities
    extends $Notifier<Set<String>> {
  Set<String> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Set<String>, Set<String>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Set<String>, Set<String>>,
              Set<String>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Filters participant presentation against the room-scoped admitted roster.
/// RoomState itself remains authoritative and unchanged.

@ProviderFor(visibleSessionParticipantLayout)
final visibleSessionParticipantLayoutProvider =
    VisibleSessionParticipantLayoutProvider._();

/// Filters participant presentation against the room-scoped admitted roster.
/// RoomState itself remains authoritative and unchanged.

final class VisibleSessionParticipantLayoutProvider
    extends
        $FunctionalProvider<
          SessionParticipantLayout,
          SessionParticipantLayout,
          SessionParticipantLayout
        >
    with $Provider<SessionParticipantLayout> {
  /// Filters participant presentation against the room-scoped admitted roster.
  /// RoomState itself remains authoritative and unchanged.
  VisibleSessionParticipantLayoutProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'visibleSessionParticipantLayoutProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          currentSessionStateProvider,
          admittedSessionParticipantIdentitiesProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies0,
          VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies1,
          VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies2,
          VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies3,
          VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies4,
          VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies5,
        },
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      admittedSessionParticipantIdentitiesProvider;
  static final $allTransitiveDependencies3 =
      AdmittedSessionParticipantIdentitiesProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies4 =
      AdmittedSessionParticipantIdentitiesProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      AdmittedSessionParticipantIdentitiesProvider.$allTransitiveDependencies4;

  @override
  String debugGetCreateSourceHash() => _$visibleSessionParticipantLayoutHash();

  @$internal
  @override
  $ProviderElement<SessionParticipantLayout> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionParticipantLayout create(Ref ref) {
    return visibleSessionParticipantLayout(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionParticipantLayout value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionParticipantLayout>(value),
    );
  }
}

String _$visibleSessionParticipantLayoutHash() =>
    r'287347aabfbcdb735c6555c8d5e5e7d0f67045f8';

/// The list of participants shown in the session.

@ProviderFor(sessionParticipants)
final sessionParticipantsProvider = SessionParticipantsProvider._();

/// The list of participants shown in the session.

final class SessionParticipantsProvider
    extends
        $FunctionalProvider<
          List<ParticipantInfo>,
          List<ParticipantInfo>,
          List<ParticipantInfo>
        >
    with $Provider<List<ParticipantInfo>> {
  /// The list of participants shown in the session.
  SessionParticipantsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionParticipantsProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          visibleSessionParticipantLayoutProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          SessionParticipantsProvider.$allTransitiveDependencies0,
          SessionParticipantsProvider.$allTransitiveDependencies1,
          SessionParticipantsProvider.$allTransitiveDependencies2,
          SessionParticipantsProvider.$allTransitiveDependencies3,
          SessionParticipantsProvider.$allTransitiveDependencies4,
          SessionParticipantsProvider.$allTransitiveDependencies5,
          SessionParticipantsProvider.$allTransitiveDependencies6,
        },
      );

  static final $allTransitiveDependencies0 =
      visibleSessionParticipantLayoutProvider;
  static final $allTransitiveDependencies1 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies5;

  @override
  String debugGetCreateSourceHash() => _$sessionParticipantsHash();

  @$internal
  @override
  $ProviderElement<List<ParticipantInfo>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  List<ParticipantInfo> create(Ref ref) {
    return sessionParticipants(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<ParticipantInfo> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<ParticipantInfo>>(value),
    );
  }
}

String _$sessionParticipantsHash() =>
    r'a5d27ffc1caa1eeaa06c95c5a5bcb2e11df8f252';

/// The local participant, once connected.

@ProviderFor(localParticipantInfo)
final localParticipantInfoProvider = LocalParticipantInfoProvider._();

/// The local participant, once connected.

final class LocalParticipantInfoProvider
    extends
        $FunctionalProvider<
          ParticipantInfo?,
          ParticipantInfo?,
          ParticipantInfo?
        >
    with $Provider<ParticipantInfo?> {
  /// The local participant, once connected.
  LocalParticipantInfoProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'localParticipantInfoProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          LocalParticipantInfoProvider.$allTransitiveDependencies0,
          LocalParticipantInfoProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$localParticipantInfoHash();

  @$internal
  @override
  $ProviderElement<ParticipantInfo?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ParticipantInfo? create(Ref ref) {
    return localParticipantInfo(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ParticipantInfo? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ParticipantInfo?>(value),
    );
  }
}

String _$localParticipantInfoHash() =>
    r'0174243906f454b40acdcbc4a3c4c086e8f13a9d';

/// Current session error as a LiveKitError, if applicable.

@ProviderFor(sessionLivekitError)
final sessionLivekitErrorProvider = SessionLivekitErrorProvider._();

/// Current session error as a LiveKitError, if applicable.

final class SessionLivekitErrorProvider
    extends
        $FunctionalProvider<
          LiveKitException?,
          LiveKitException?,
          LiveKitException?
        >
    with $Provider<LiveKitException?> {
  /// Current session error as a LiveKitError, if applicable.
  SessionLivekitErrorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionLivekitErrorProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionErrorProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          SessionLivekitErrorProvider.$allTransitiveDependencies0,
          SessionLivekitErrorProvider.$allTransitiveDependencies1,
          SessionLivekitErrorProvider.$allTransitiveDependencies2,
        ],
      );

  static final $allTransitiveDependencies0 = sessionErrorProvider;
  static final $allTransitiveDependencies1 =
      SessionErrorProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      SessionErrorProvider.$allTransitiveDependencies1;

  @override
  String debugGetCreateSourceHash() => _$sessionLivekitErrorHash();

  @$internal
  @override
  $ProviderElement<LiveKitException?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  LiveKitException? create(Ref ref) {
    return sessionLivekitError(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(LiveKitException? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<LiveKitException?>(value),
    );
  }
}

String _$sessionLivekitErrorHash() =>
    r'db1f3228dbf9496c005a98d72ee1a2f3602dc3da';

/// Current session error as a DisconnectionError, if applicable.

@ProviderFor(disconnectionReason)
final disconnectionReasonProvider = DisconnectionReasonProvider._();

/// Current session error as a DisconnectionError, if applicable.

final class DisconnectionReasonProvider
    extends
        $FunctionalProvider<
          DisconnectReason?,
          DisconnectReason?,
          DisconnectReason?
        >
    with $Provider<DisconnectReason?> {
  /// Current session error as a DisconnectionError, if applicable.
  DisconnectionReasonProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'disconnectionReasonProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionErrorProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          DisconnectionReasonProvider.$allTransitiveDependencies0,
          DisconnectionReasonProvider.$allTransitiveDependencies1,
          DisconnectionReasonProvider.$allTransitiveDependencies2,
        ],
      );

  static final $allTransitiveDependencies0 = sessionErrorProvider;
  static final $allTransitiveDependencies1 =
      SessionErrorProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      SessionErrorProvider.$allTransitiveDependencies1;

  @override
  String debugGetCreateSourceHash() => _$disconnectionReasonHash();

  @$internal
  @override
  $ProviderElement<DisconnectReason?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DisconnectReason? create(Ref ref) {
    return disconnectionReason(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DisconnectReason? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DisconnectReason?>(value),
    );
  }
}

String _$disconnectionReasonHash() =>
    r'7101bc468c99e2f90e436d6c68716a3fee19cdcb';

/// Whether the keeper is currently disconnected.

@ProviderFor(hasKeeperDisconnected)
final hasKeeperDisconnectedProvider = HasKeeperDisconnectedProvider._();

/// Whether the keeper is currently disconnected.

final class HasKeeperDisconnectedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the keeper is currently disconnected.
  HasKeeperDisconnectedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'hasKeeperDisconnectedProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          HasKeeperDisconnectedProvider.$allTransitiveDependencies0,
          HasKeeperDisconnectedProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$hasKeeperDisconnectedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return hasKeeperDisconnected(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$hasKeeperDisconnectedHash() =>
    r'd4368b63194733d75c4d556997e6f84e2b4f399c';

/// All chat messages, projected from their session-owned service.

@ProviderFor(sessionMessages)
final sessionMessagesProvider = SessionMessagesProvider._();

/// All chat messages, projected from their session-owned service.

final class SessionMessagesProvider
    extends
        $FunctionalProvider<
          List<SessionChatMessage>,
          List<SessionChatMessage>,
          List<SessionChatMessage>
        >
    with $Provider<List<SessionChatMessage>> {
  /// All chat messages, projected from their session-owned service.
  SessionMessagesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionMessagesProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          SessionMessagesProvider.$allTransitiveDependencies0,
          SessionMessagesProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$sessionMessagesHash();

  @$internal
  @override
  $ProviderElement<List<SessionChatMessage>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  List<SessionChatMessage> create(Ref ref) {
    return sessionMessages(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<SessionChatMessage> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<SessionChatMessage>>(value),
    );
  }
}

String _$sessionMessagesHash() => r'd006ec29ae59177493ca7e70a7fd1b7ceae258f2';

/// Messages visible in a single chat thread.

@ProviderFor(sessionThreadMessages)
final sessionThreadMessagesProvider = SessionThreadMessagesFamily._();

/// Messages visible in a single chat thread.

final class SessionThreadMessagesProvider
    extends
        $FunctionalProvider<
          List<SessionChatMessage>,
          List<SessionChatMessage>,
          List<SessionChatMessage>
        >
    with $Provider<List<SessionChatMessage>> {
  /// Messages visible in a single chat thread.
  SessionThreadMessagesProvider._({
    required SessionThreadMessagesFamily super.from,
    required ({String? localIdentity, String? threadTarget}) super.argument,
  }) : super(
         retry: null,
         name: r'sessionThreadMessagesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  static final $allTransitiveDependencies0 = sessionMessagesProvider;
  static final $allTransitiveDependencies1 =
      SessionMessagesProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      SessionMessagesProvider.$allTransitiveDependencies1;

  @override
  String debugGetCreateSourceHash() => _$sessionThreadMessagesHash();

  @override
  String toString() {
    return r'sessionThreadMessagesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<List<SessionChatMessage>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  List<SessionChatMessage> create(Ref ref) {
    final argument =
        this.argument as ({String? localIdentity, String? threadTarget});
    return sessionThreadMessages(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(List<SessionChatMessage> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<List<SessionChatMessage>>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SessionThreadMessagesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$sessionThreadMessagesHash() =>
    r'9c6aac7ae0b1cae15709104daa31df71928de559';

/// Messages visible in a single chat thread.

final class SessionThreadMessagesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          List<SessionChatMessage>,
          ({String? localIdentity, String? threadTarget})
        > {
  SessionThreadMessagesFamily._()
    : super(
        retry: null,
        name: r'sessionThreadMessagesProvider',
        dependencies: <ProviderOrFamily>[sessionMessagesProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          SessionThreadMessagesProvider.$allTransitiveDependencies0,
          SessionThreadMessagesProvider.$allTransitiveDependencies1,
          SessionThreadMessagesProvider.$allTransitiveDependencies2,
        ],
        isAutoDispose: true,
      );

  /// Messages visible in a single chat thread.

  SessionThreadMessagesProvider call(
    ({String? localIdentity, String? threadTarget}) thread,
  ) => SessionThreadMessagesProvider._(argument: thread, from: this);

  @override
  String toString() => r'sessionThreadMessagesProvider';
}

@ProviderFor(SessionPresentation)
final sessionPresentationProvider = SessionPresentationProvider._();

final class SessionPresentationProvider
    extends $NotifierProvider<SessionPresentation, SessionPresentationState> {
  SessionPresentationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionPresentationProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          sessionScopeProvider,
          currentSessionProvider,
          sessionChatThreadTargetProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          SessionPresentationProvider.$allTransitiveDependencies0,
          SessionPresentationProvider.$allTransitiveDependencies1,
          SessionPresentationProvider.$allTransitiveDependencies2,
          SessionPresentationProvider.$allTransitiveDependencies3,
          SessionPresentationProvider.$allTransitiveDependencies4,
          SessionPresentationProvider.$allTransitiveDependencies5,
          SessionPresentationProvider.$allTransitiveDependencies6,
          SessionPresentationProvider.$allTransitiveDependencies7,
          SessionPresentationProvider.$allTransitiveDependencies8,
          SessionPresentationProvider.$allTransitiveDependencies9,
          SessionPresentationProvider.$allTransitiveDependencies10,
          SessionPresentationProvider.$allTransitiveDependencies11,
          SessionPresentationProvider.$allTransitiveDependencies12,
        },
      );

  static final $allTransitiveDependencies0 = sessionScopeProvider;
  static final $allTransitiveDependencies1 = currentSessionProvider;
  static final $allTransitiveDependencies2 = sessionChatThreadTargetProvider;
  static final $allTransitiveDependencies3 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies5;
  static final $allTransitiveDependencies7 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies6;
  static final $allTransitiveDependencies8 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies7;
  static final $allTransitiveDependencies9 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies8;
  static final $allTransitiveDependencies10 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies9;
  static final $allTransitiveDependencies11 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies10;
  static final $allTransitiveDependencies12 =
      SessionChatThreadTargetProvider.$allTransitiveDependencies11;

  @override
  String debugGetCreateSourceHash() => _$sessionPresentationHash();

  @$internal
  @override
  SessionPresentation create() => SessionPresentation();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionPresentationState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionPresentationState>(value),
    );
  }
}

String _$sessionPresentationHash() =>
    r'ceca6a6b1d3422ba1c349f7dd5a76af599fa01bd';

abstract class _$SessionPresentation
    extends $Notifier<SessionPresentationState> {
  SessionPresentationState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<SessionPresentationState, SessionPresentationState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SessionPresentationState, SessionPresentationState>,
              SessionPresentationState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

@ProviderFor(sessionChatSelected)
final sessionChatSelectedProvider = SessionChatSelectedProvider._();

final class SessionChatSelectedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  SessionChatSelectedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionChatSelectedProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionPresentationProvider],
        $allTransitiveDependencies: <ProviderOrFamily>{
          SessionChatSelectedProvider.$allTransitiveDependencies0,
          SessionChatSelectedProvider.$allTransitiveDependencies1,
          SessionChatSelectedProvider.$allTransitiveDependencies2,
          SessionChatSelectedProvider.$allTransitiveDependencies3,
          SessionChatSelectedProvider.$allTransitiveDependencies4,
          SessionChatSelectedProvider.$allTransitiveDependencies5,
          SessionChatSelectedProvider.$allTransitiveDependencies6,
          SessionChatSelectedProvider.$allTransitiveDependencies7,
          SessionChatSelectedProvider.$allTransitiveDependencies8,
          SessionChatSelectedProvider.$allTransitiveDependencies9,
          SessionChatSelectedProvider.$allTransitiveDependencies10,
          SessionChatSelectedProvider.$allTransitiveDependencies11,
          SessionChatSelectedProvider.$allTransitiveDependencies12,
          SessionChatSelectedProvider.$allTransitiveDependencies13,
        },
      );

  static final $allTransitiveDependencies0 = sessionPresentationProvider;
  static final $allTransitiveDependencies1 =
      SessionPresentationProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      SessionPresentationProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      SessionPresentationProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      SessionPresentationProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      SessionPresentationProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      SessionPresentationProvider.$allTransitiveDependencies5;
  static final $allTransitiveDependencies7 =
      SessionPresentationProvider.$allTransitiveDependencies6;
  static final $allTransitiveDependencies8 =
      SessionPresentationProvider.$allTransitiveDependencies7;
  static final $allTransitiveDependencies9 =
      SessionPresentationProvider.$allTransitiveDependencies8;
  static final $allTransitiveDependencies10 =
      SessionPresentationProvider.$allTransitiveDependencies9;
  static final $allTransitiveDependencies11 =
      SessionPresentationProvider.$allTransitiveDependencies10;
  static final $allTransitiveDependencies12 =
      SessionPresentationProvider.$allTransitiveDependencies11;
  static final $allTransitiveDependencies13 =
      SessionPresentationProvider.$allTransitiveDependencies12;

  @override
  String debugGetCreateSourceHash() => _$sessionChatSelectedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return sessionChatSelected(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$sessionChatSelectedHash() =>
    r'9211fc31f94bf94a3face0866e8ca7386fe9094d';

@ProviderFor(sessionPromptsSelected)
final sessionPromptsSelectedProvider = SessionPromptsSelectedProvider._();

final class SessionPromptsSelectedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  SessionPromptsSelectedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionPromptsSelectedProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionPresentationProvider],
        $allTransitiveDependencies: <ProviderOrFamily>{
          SessionPromptsSelectedProvider.$allTransitiveDependencies0,
          SessionPromptsSelectedProvider.$allTransitiveDependencies1,
          SessionPromptsSelectedProvider.$allTransitiveDependencies2,
          SessionPromptsSelectedProvider.$allTransitiveDependencies3,
          SessionPromptsSelectedProvider.$allTransitiveDependencies4,
          SessionPromptsSelectedProvider.$allTransitiveDependencies5,
          SessionPromptsSelectedProvider.$allTransitiveDependencies6,
          SessionPromptsSelectedProvider.$allTransitiveDependencies7,
          SessionPromptsSelectedProvider.$allTransitiveDependencies8,
          SessionPromptsSelectedProvider.$allTransitiveDependencies9,
          SessionPromptsSelectedProvider.$allTransitiveDependencies10,
          SessionPromptsSelectedProvider.$allTransitiveDependencies11,
          SessionPromptsSelectedProvider.$allTransitiveDependencies12,
          SessionPromptsSelectedProvider.$allTransitiveDependencies13,
        },
      );

  static final $allTransitiveDependencies0 = sessionPresentationProvider;
  static final $allTransitiveDependencies1 =
      SessionPresentationProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      SessionPresentationProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      SessionPresentationProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      SessionPresentationProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      SessionPresentationProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      SessionPresentationProvider.$allTransitiveDependencies5;
  static final $allTransitiveDependencies7 =
      SessionPresentationProvider.$allTransitiveDependencies6;
  static final $allTransitiveDependencies8 =
      SessionPresentationProvider.$allTransitiveDependencies7;
  static final $allTransitiveDependencies9 =
      SessionPresentationProvider.$allTransitiveDependencies8;
  static final $allTransitiveDependencies10 =
      SessionPresentationProvider.$allTransitiveDependencies9;
  static final $allTransitiveDependencies11 =
      SessionPresentationProvider.$allTransitiveDependencies10;
  static final $allTransitiveDependencies12 =
      SessionPresentationProvider.$allTransitiveDependencies11;
  static final $allTransitiveDependencies13 =
      SessionPresentationProvider.$allTransitiveDependencies12;

  @override
  String debugGetCreateSourceHash() => _$sessionPromptsSelectedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return sessionPromptsSelected(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$sessionPromptsSelectedHash() =>
    r'36efa3e2e055f2af024798b2af0c6062fcfce223';

@ProviderFor(sessionAdmissionSelected)
final sessionAdmissionSelectedProvider = SessionAdmissionSelectedProvider._();

final class SessionAdmissionSelectedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  SessionAdmissionSelectedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionAdmissionSelectedProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionPresentationProvider],
        $allTransitiveDependencies: <ProviderOrFamily>{
          SessionAdmissionSelectedProvider.$allTransitiveDependencies0,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies1,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies2,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies3,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies4,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies5,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies6,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies7,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies8,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies9,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies10,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies11,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies12,
          SessionAdmissionSelectedProvider.$allTransitiveDependencies13,
        },
      );

  static final $allTransitiveDependencies0 = sessionPresentationProvider;
  static final $allTransitiveDependencies1 =
      SessionPresentationProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      SessionPresentationProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      SessionPresentationProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      SessionPresentationProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      SessionPresentationProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      SessionPresentationProvider.$allTransitiveDependencies5;
  static final $allTransitiveDependencies7 =
      SessionPresentationProvider.$allTransitiveDependencies6;
  static final $allTransitiveDependencies8 =
      SessionPresentationProvider.$allTransitiveDependencies7;
  static final $allTransitiveDependencies9 =
      SessionPresentationProvider.$allTransitiveDependencies8;
  static final $allTransitiveDependencies10 =
      SessionPresentationProvider.$allTransitiveDependencies9;
  static final $allTransitiveDependencies11 =
      SessionPresentationProvider.$allTransitiveDependencies10;
  static final $allTransitiveDependencies12 =
      SessionPresentationProvider.$allTransitiveDependencies11;
  static final $allTransitiveDependencies13 =
      SessionPresentationProvider.$allTransitiveDependencies12;

  @override
  String debugGetCreateSourceHash() => _$sessionAdmissionSelectedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return sessionAdmissionSelected(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$sessionAdmissionSelectedHash() =>
    r'99d062096cb645fba0e5a278055ae6e761c9dfb9';

/// Current in-call thread. Null is the Everyone group thread.
///
/// Scoped alongside [SessionPresentation]; a thread target from a previous circle
/// names a keeper who isn't in this one, and every send would be rejected.

@ProviderFor(SessionChatThreadTarget)
final sessionChatThreadTargetProvider = SessionChatThreadTargetProvider._();

/// Current in-call thread. Null is the Everyone group thread.
///
/// Scoped alongside [SessionPresentation]; a thread target from a previous circle
/// names a keeper who isn't in this one, and every send would be rejected.
final class SessionChatThreadTargetProvider
    extends $NotifierProvider<SessionChatThreadTarget, String?> {
  /// Current in-call thread. Null is the Everyone group thread.
  ///
  /// Scoped alongside [SessionPresentation]; a thread target from a previous circle
  /// names a keeper who isn't in this one, and every send would be rejected.
  SessionChatThreadTargetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionChatThreadTargetProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          sessionScopeProvider,
          currentSessionProvider,
          sessionParticipantsProvider,
          localParticipantIdentityProvider,
          keeperIdentityProvider,
          currentSessionEventProvider,
          sessionMessagesProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          SessionChatThreadTargetProvider.$allTransitiveDependencies0,
          SessionChatThreadTargetProvider.$allTransitiveDependencies1,
          SessionChatThreadTargetProvider.$allTransitiveDependencies2,
          SessionChatThreadTargetProvider.$allTransitiveDependencies3,
          SessionChatThreadTargetProvider.$allTransitiveDependencies4,
          SessionChatThreadTargetProvider.$allTransitiveDependencies5,
          SessionChatThreadTargetProvider.$allTransitiveDependencies6,
          SessionChatThreadTargetProvider.$allTransitiveDependencies7,
          SessionChatThreadTargetProvider.$allTransitiveDependencies8,
          SessionChatThreadTargetProvider.$allTransitiveDependencies9,
          SessionChatThreadTargetProvider.$allTransitiveDependencies10,
          SessionChatThreadTargetProvider.$allTransitiveDependencies11,
        },
      );

  static final $allTransitiveDependencies0 = sessionScopeProvider;
  static final $allTransitiveDependencies1 = currentSessionProvider;
  static final $allTransitiveDependencies2 = sessionParticipantsProvider;
  static final $allTransitiveDependencies3 =
      SessionParticipantsProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies4 =
      SessionParticipantsProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies5 =
      SessionParticipantsProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies6 =
      SessionParticipantsProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies7 =
      SessionParticipantsProvider.$allTransitiveDependencies6;
  static final $allTransitiveDependencies8 = localParticipantIdentityProvider;
  static final $allTransitiveDependencies9 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies10 = currentSessionEventProvider;
  static final $allTransitiveDependencies11 = sessionMessagesProvider;

  @override
  String debugGetCreateSourceHash() => _$sessionChatThreadTargetHash();

  @$internal
  @override
  SessionChatThreadTarget create() => SessionChatThreadTarget();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$sessionChatThreadTargetHash() =>
    r'19cff556f5e82983a054e9df6cdd78db20e5d5cf';

/// Current in-call thread. Null is the Everyone group thread.
///
/// Scoped alongside [SessionPresentation]; a thread target from a previous circle
/// names a keeper who isn't in this one, and every send would be rejected.

abstract class _$SessionChatThreadTarget extends $Notifier<String?> {
  String? build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<String?, String?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<String?, String?>,
              String?,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Threads with incoming messages the user has not viewed in the session.

@ProviderFor(SessionChatUnreadThreads)
final sessionChatUnreadThreadsProvider = SessionChatUnreadThreadsProvider._();

/// Threads with incoming messages the user has not viewed in the session.
final class SessionChatUnreadThreadsProvider
    extends $NotifierProvider<SessionChatUnreadThreads, Set<String?>> {
  /// Threads with incoming messages the user has not viewed in the session.
  SessionChatUnreadThreadsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionChatUnreadThreadsProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          currentSessionProvider,
          sessionChatUnreadSnapshotsProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>[
          SessionChatUnreadThreadsProvider.$allTransitiveDependencies0,
          SessionChatUnreadThreadsProvider.$allTransitiveDependencies1,
          SessionChatUnreadThreadsProvider.$allTransitiveDependencies2,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 = sessionChatUnreadSnapshotsProvider;

  @override
  String debugGetCreateSourceHash() => _$sessionChatUnreadThreadsHash();

  @$internal
  @override
  SessionChatUnreadThreads create() => SessionChatUnreadThreads();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Set<String?> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Set<String?>>(value),
    );
  }
}

String _$sessionChatUnreadThreadsHash() =>
    r'e5d9a4c61f9f2a3b053a68f3f665d8720adae8fc';

/// Threads with incoming messages the user has not viewed in the session.

abstract class _$SessionChatUnreadThreads extends $Notifier<Set<String?>> {
  Set<String?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<Set<String?>, Set<String?>>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<Set<String?>, Set<String?>>,
              Set<String?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Most recently unread thread, including the Everyone thread when selected.

@ProviderFor(latestUnreadSessionChatThread)
final latestUnreadSessionChatThreadProvider =
    LatestUnreadSessionChatThreadProvider._();

/// Most recently unread thread, including the Everyone thread when selected.

final class LatestUnreadSessionChatThreadProvider
    extends
        $FunctionalProvider<
          ({String? thread})?,
          ({String? thread})?,
          ({String? thread})?
        >
    with $Provider<({String? thread})?> {
  /// Most recently unread thread, including the Everyone thread when selected.
  LatestUnreadSessionChatThreadProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'latestUnreadSessionChatThreadProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionChatUnreadThreadsProvider],
        $allTransitiveDependencies: <ProviderOrFamily>{
          LatestUnreadSessionChatThreadProvider.$allTransitiveDependencies0,
          LatestUnreadSessionChatThreadProvider.$allTransitiveDependencies1,
          LatestUnreadSessionChatThreadProvider.$allTransitiveDependencies2,
          LatestUnreadSessionChatThreadProvider.$allTransitiveDependencies3,
        },
      );

  static final $allTransitiveDependencies0 = sessionChatUnreadThreadsProvider;
  static final $allTransitiveDependencies1 =
      SessionChatUnreadThreadsProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      SessionChatUnreadThreadsProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      SessionChatUnreadThreadsProvider.$allTransitiveDependencies2;

  @override
  String debugGetCreateSourceHash() => _$latestUnreadSessionChatThreadHash();

  @$internal
  @override
  $ProviderElement<({String? thread})?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ({String? thread})? create(Ref ref) {
    return latestUnreadSessionChatThread(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(({String? thread})? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<({String? thread})?>(value),
    );
  }
}

String _$latestUnreadSessionChatThreadHash() =>
    r'86fbde4645c4e36f623d7aee83a82b92f6582430';

/// Last chat message if available.

@ProviderFor(lastSessionMessage)
final lastSessionMessageProvider = LastSessionMessageProvider._();

/// Last chat message if available.

final class LastSessionMessageProvider
    extends
        $FunctionalProvider<
          SessionChatMessage?,
          SessionChatMessage?,
          SessionChatMessage?
        >
    with $Provider<SessionChatMessage?> {
  /// Last chat message if available.
  LastSessionMessageProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'lastSessionMessageProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[sessionMessagesProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          LastSessionMessageProvider.$allTransitiveDependencies0,
          LastSessionMessageProvider.$allTransitiveDependencies1,
          LastSessionMessageProvider.$allTransitiveDependencies2,
        ],
      );

  static final $allTransitiveDependencies0 = sessionMessagesProvider;
  static final $allTransitiveDependencies1 =
      SessionMessagesProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      SessionMessagesProvider.$allTransitiveDependencies1;

  @override
  String debugGetCreateSourceHash() => _$lastSessionMessageHash();

  @$internal
  @override
  $ProviderElement<SessionChatMessage?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionChatMessage? create(Ref ref) {
    return lastSessionMessage(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionChatMessage? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionChatMessage?>(value),
    );
  }
}

String _$lastSessionMessageHash() =>
    r'31e78e019b591d4e379a8409bf15ddab37c1cb28';

/// Current round prompt projected by the server from its SessionPrompt record.

@ProviderFor(currentSessionPrompt)
final currentSessionPromptProvider = CurrentSessionPromptProvider._();

/// Current round prompt projected by the server from its SessionPrompt record.

final class CurrentSessionPromptProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// Current round prompt projected by the server from its SessionPrompt record.
  CurrentSessionPromptProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentSessionPromptProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          CurrentSessionPromptProvider.$allTransitiveDependencies0,
          CurrentSessionPromptProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$currentSessionPromptHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return currentSessionPrompt(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$currentSessionPromptHash() =>
    r'4bb4ac53550d23b575ea617feadc20cdbb781a8a';

@ProviderFor(keeperIdentity)
final keeperIdentityProvider = KeeperIdentityProvider._();

final class KeeperIdentityProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  KeeperIdentityProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'keeperIdentityProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          KeeperIdentityProvider.$allTransitiveDependencies0,
          KeeperIdentityProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$keeperIdentityHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return keeperIdentity(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$keeperIdentityHash() => r'33c31fab7c5b3cabd5681952425916f6d0d8a47b';

@ProviderFor(speakingNowIdentity)
final speakingNowIdentityProvider = SpeakingNowIdentityProvider._();

final class SpeakingNowIdentityProvider
    extends $FunctionalProvider<String, String, String>
    with $Provider<String> {
  SpeakingNowIdentityProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'speakingNowIdentityProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          visibleSessionParticipantLayoutProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          SpeakingNowIdentityProvider.$allTransitiveDependencies0,
          SpeakingNowIdentityProvider.$allTransitiveDependencies1,
          SpeakingNowIdentityProvider.$allTransitiveDependencies2,
          SpeakingNowIdentityProvider.$allTransitiveDependencies3,
          SpeakingNowIdentityProvider.$allTransitiveDependencies4,
          SpeakingNowIdentityProvider.$allTransitiveDependencies5,
          SpeakingNowIdentityProvider.$allTransitiveDependencies6,
        },
      );

  static final $allTransitiveDependencies0 =
      visibleSessionParticipantLayoutProvider;
  static final $allTransitiveDependencies1 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies5;

  @override
  String debugGetCreateSourceHash() => _$speakingNowIdentityHash();

  @$internal
  @override
  $ProviderElement<String> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String create(Ref ref) {
    return speakingNowIdentity(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String>(value),
    );
  }
}

String _$speakingNowIdentityHash() =>
    r'96a30976f5c33bf598edba1073c5773028508f9a';

@ProviderFor(nextSpeakerIdentity)
final nextSpeakerIdentityProvider = NextSpeakerIdentityProvider._();

final class NextSpeakerIdentityProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  NextSpeakerIdentityProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'nextSpeakerIdentityProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          visibleSessionParticipantLayoutProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          NextSpeakerIdentityProvider.$allTransitiveDependencies0,
          NextSpeakerIdentityProvider.$allTransitiveDependencies1,
          NextSpeakerIdentityProvider.$allTransitiveDependencies2,
          NextSpeakerIdentityProvider.$allTransitiveDependencies3,
          NextSpeakerIdentityProvider.$allTransitiveDependencies4,
          NextSpeakerIdentityProvider.$allTransitiveDependencies5,
          NextSpeakerIdentityProvider.$allTransitiveDependencies6,
        },
      );

  static final $allTransitiveDependencies0 =
      visibleSessionParticipantLayoutProvider;
  static final $allTransitiveDependencies1 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies5;

  @override
  String debugGetCreateSourceHash() => _$nextSpeakerIdentityHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return nextSpeakerIdentity(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$nextSpeakerIdentityHash() =>
    r'ff532fec5d4515a0eef4126a3fe4c13116d77d9b';

/// Whether the keeper participant is currently present in the room.

@ProviderFor(hasKeeper)
final hasKeeperProvider = HasKeeperProvider._();

/// Whether the keeper participant is currently present in the room.

final class HasKeeperProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the keeper participant is currently present in the room.
  HasKeeperProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'hasKeeperProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          HasKeeperProvider.$allTransitiveDependencies0,
          HasKeeperProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$hasKeeperHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return hasKeeper(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$hasKeeperHash() => r'f8cf3469edf5bb396aad98c56a1a023178f0fd25';

/// Participant currently featured in the room layout.

@ProviderFor(featuredParticipant)
final featuredParticipantProvider = FeaturedParticipantProvider._();

/// Participant currently featured in the room layout.

final class FeaturedParticipantProvider
    extends
        $FunctionalProvider<
          ParticipantInfo?,
          ParticipantInfo?,
          ParticipantInfo?
        >
    with $Provider<ParticipantInfo?> {
  /// Participant currently featured in the room layout.
  FeaturedParticipantProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'featuredParticipantProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          currentSessionStateProvider,
          visibleSessionParticipantLayoutProvider,
          keeperIdentityProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          FeaturedParticipantProvider.$allTransitiveDependencies0,
          FeaturedParticipantProvider.$allTransitiveDependencies1,
          FeaturedParticipantProvider.$allTransitiveDependencies2,
          FeaturedParticipantProvider.$allTransitiveDependencies3,
          FeaturedParticipantProvider.$allTransitiveDependencies4,
          FeaturedParticipantProvider.$allTransitiveDependencies5,
          FeaturedParticipantProvider.$allTransitiveDependencies6,
        },
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      visibleSessionParticipantLayoutProvider;
  static final $allTransitiveDependencies3 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies5;

  @override
  String debugGetCreateSourceHash() => _$featuredParticipantHash();

  @$internal
  @override
  $ProviderElement<ParticipantInfo?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ParticipantInfo? create(Ref ref) {
    return featuredParticipant(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ParticipantInfo? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ParticipantInfo?>(value),
    );
  }
}

String _$featuredParticipantHash() =>
    r'29f35509a662792230441c7a23447cdabcba2433';

/// The wall-clock time when the current featured turn began.
/// Null while no speaker is featured.

@ProviderFor(featuredTurnStartTime)
final featuredTurnStartTimeProvider = FeaturedTurnStartTimeProvider._();

/// The wall-clock time when the current featured turn began.
/// Null while no speaker is featured.

final class FeaturedTurnStartTimeProvider
    extends $FunctionalProvider<DateTime?, DateTime?, DateTime?>
    with $Provider<DateTime?> {
  /// The wall-clock time when the current featured turn began.
  /// Null while no speaker is featured.
  FeaturedTurnStartTimeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'featuredTurnStartTimeProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[currentSessionStateProvider],
        $allTransitiveDependencies: <ProviderOrFamily>[
          FeaturedTurnStartTimeProvider.$allTransitiveDependencies0,
          FeaturedTurnStartTimeProvider.$allTransitiveDependencies1,
        ],
      );

  static final $allTransitiveDependencies0 = currentSessionStateProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionStateProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$featuredTurnStartTimeHash();

  @$internal
  @override
  $ProviderElement<DateTime?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DateTime? create(Ref ref) {
    return featuredTurnStartTime(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DateTime? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DateTime?>(value),
    );
  }
}

String _$featuredTurnStartTimeHash() =>
    r'1627bec50b9acab8aceb8ae33e1c10063a7c89d4';

/// Participant expected to speak next.

@ProviderFor(speakingNextParticipant)
final speakingNextParticipantProvider = SpeakingNextParticipantProvider._();

/// Participant expected to speak next.

final class SpeakingNextParticipantProvider
    extends
        $FunctionalProvider<
          ParticipantInfo?,
          ParticipantInfo?,
          ParticipantInfo?
        >
    with $Provider<ParticipantInfo?> {
  /// Participant expected to speak next.
  SpeakingNextParticipantProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'speakingNextParticipantProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          visibleSessionParticipantLayoutProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          SpeakingNextParticipantProvider.$allTransitiveDependencies0,
          SpeakingNextParticipantProvider.$allTransitiveDependencies1,
          SpeakingNextParticipantProvider.$allTransitiveDependencies2,
          SpeakingNextParticipantProvider.$allTransitiveDependencies3,
          SpeakingNextParticipantProvider.$allTransitiveDependencies4,
          SpeakingNextParticipantProvider.$allTransitiveDependencies5,
          SpeakingNextParticipantProvider.$allTransitiveDependencies6,
        },
      );

  static final $allTransitiveDependencies0 =
      visibleSessionParticipantLayoutProvider;
  static final $allTransitiveDependencies1 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 =
      VisibleSessionParticipantLayoutProvider.$allTransitiveDependencies5;

  @override
  String debugGetCreateSourceHash() => _$speakingNextParticipantHash();

  @$internal
  @override
  $ProviderElement<ParticipantInfo?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ParticipantInfo? create(Ref ref) {
    return speakingNextParticipant(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ParticipantInfo? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ParticipantInfo?>(value),
    );
  }
}

String _$speakingNextParticipantHash() =>
    r'b5e96f3bd5664c6538cb1e4a9479b666f129e9ad';

/// Active session payload.

@ProviderFor(currentSessionEvent)
final currentSessionEventProvider = CurrentSessionEventProvider._();

/// Active session payload.

final class CurrentSessionEventProvider
    extends
        $FunctionalProvider<
          SessionDetailSchema?,
          SessionDetailSchema?,
          SessionDetailSchema?
        >
    with $Provider<SessionDetailSchema?> {
  /// Active session payload.
  CurrentSessionEventProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentSessionEventProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          currentSessionProvider,
          currentSessionRuntimeProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          CurrentSessionEventProvider.$allTransitiveDependencies0,
          CurrentSessionEventProvider.$allTransitiveDependencies1,
          CurrentSessionEventProvider.$allTransitiveDependencies2,
          CurrentSessionEventProvider.$allTransitiveDependencies3,
        },
      );

  static final $allTransitiveDependencies0 = currentSessionProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 = currentSessionRuntimeProvider;
  static final $allTransitiveDependencies3 =
      CurrentSessionRuntimeProvider.$allTransitiveDependencies2;

  @override
  String debugGetCreateSourceHash() => _$currentSessionEventHash();

  @$internal
  @override
  $ProviderElement<SessionDetailSchema?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionDetailSchema? create(Ref ref) {
    return currentSessionEvent(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionDetailSchema? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionDetailSchema?>(value),
    );
  }
}

String _$currentSessionEventHash() =>
    r'535f77c01010461a4c614895c1ca98621294f380';

/// Whether the signed-in user is keeper for the current session.

@ProviderFor(isCurrentUserKeeper)
final isCurrentUserKeeperProvider = IsCurrentUserKeeperProvider._();

/// Whether the signed-in user is keeper for the current session.

final class IsCurrentUserKeeperProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the signed-in user is keeper for the current session.
  IsCurrentUserKeeperProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'isCurrentUserKeeperProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          currentSessionProvider,
          keeperIdentityProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          IsCurrentUserKeeperProvider.$allTransitiveDependencies0,
          IsCurrentUserKeeperProvider.$allTransitiveDependencies1,
          IsCurrentUserKeeperProvider.$allTransitiveDependencies2,
          IsCurrentUserKeeperProvider.$allTransitiveDependencies3,
        },
      );

  static final $allTransitiveDependencies0 = currentSessionProvider;
  static final $allTransitiveDependencies1 =
      CurrentSessionProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 = keeperIdentityProvider;
  static final $allTransitiveDependencies3 =
      KeeperIdentityProvider.$allTransitiveDependencies0;

  @override
  String debugGetCreateSourceHash() => _$isCurrentUserKeeperHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return isCurrentUserKeeper(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$isCurrentUserKeeperHash() =>
    r'3d089eb9b7287165b5482187322a4135256857d8';

/// Whether it's the current user's turn to speak.

@ProviderFor(isMyTurn)
final isMyTurnProvider = IsMyTurnProvider._();

/// Whether it's the current user's turn to speak.

final class IsMyTurnProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether it's the current user's turn to speak.
  IsMyTurnProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'isMyTurnProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          localParticipantIdentityProvider,
          speakingNowIdentityProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          IsMyTurnProvider.$allTransitiveDependencies0,
          IsMyTurnProvider.$allTransitiveDependencies1,
          IsMyTurnProvider.$allTransitiveDependencies2,
          IsMyTurnProvider.$allTransitiveDependencies3,
          IsMyTurnProvider.$allTransitiveDependencies4,
          IsMyTurnProvider.$allTransitiveDependencies5,
          IsMyTurnProvider.$allTransitiveDependencies6,
          IsMyTurnProvider.$allTransitiveDependencies7,
          IsMyTurnProvider.$allTransitiveDependencies8,
          IsMyTurnProvider.$allTransitiveDependencies9,
        },
      );

  static final $allTransitiveDependencies0 = localParticipantIdentityProvider;
  static final $allTransitiveDependencies1 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 = speakingNowIdentityProvider;
  static final $allTransitiveDependencies7 =
      SpeakingNowIdentityProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies8 =
      SpeakingNowIdentityProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies9 =
      SpeakingNowIdentityProvider.$allTransitiveDependencies4;

  @override
  String debugGetCreateSourceHash() => _$isMyTurnHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return isMyTurn(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$isMyTurnHash() => r'48122ae72270b4e7d8bfc099bb96b89cfeb688e7';

/// Whether the current user is next to speak.

@ProviderFor(amNextSpeaker)
final amNextSpeakerProvider = AmNextSpeakerProvider._();

/// Whether the current user is next to speak.

final class AmNextSpeakerProvider extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the current user is next to speak.
  AmNextSpeakerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'amNextSpeakerProvider',
        isAutoDispose: true,
        dependencies: <ProviderOrFamily>[
          localParticipantIdentityProvider,
          nextSpeakerIdentityProvider,
        ],
        $allTransitiveDependencies: <ProviderOrFamily>{
          AmNextSpeakerProvider.$allTransitiveDependencies0,
          AmNextSpeakerProvider.$allTransitiveDependencies1,
          AmNextSpeakerProvider.$allTransitiveDependencies2,
          AmNextSpeakerProvider.$allTransitiveDependencies3,
          AmNextSpeakerProvider.$allTransitiveDependencies4,
          AmNextSpeakerProvider.$allTransitiveDependencies5,
          AmNextSpeakerProvider.$allTransitiveDependencies6,
          AmNextSpeakerProvider.$allTransitiveDependencies7,
          AmNextSpeakerProvider.$allTransitiveDependencies8,
          AmNextSpeakerProvider.$allTransitiveDependencies9,
        },
      );

  static final $allTransitiveDependencies0 = localParticipantIdentityProvider;
  static final $allTransitiveDependencies1 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies2 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies1;
  static final $allTransitiveDependencies3 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies2;
  static final $allTransitiveDependencies4 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies5 =
      LocalParticipantIdentityProvider.$allTransitiveDependencies4;
  static final $allTransitiveDependencies6 = nextSpeakerIdentityProvider;
  static final $allTransitiveDependencies7 =
      NextSpeakerIdentityProvider.$allTransitiveDependencies0;
  static final $allTransitiveDependencies8 =
      NextSpeakerIdentityProvider.$allTransitiveDependencies3;
  static final $allTransitiveDependencies9 =
      NextSpeakerIdentityProvider.$allTransitiveDependencies4;

  @override
  String debugGetCreateSourceHash() => _$amNextSpeakerHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return amNextSpeaker(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$amNextSpeakerHash() => r'367789500c1f18d4431062591ad70cb00e2c750e';

@ProviderFor(SelfViewSettings)
final selfViewSettingsProvider = SelfViewSettingsProvider._();

final class SelfViewSettingsProvider
    extends $NotifierProvider<SelfViewSettings, SelfViewState> {
  SelfViewSettingsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'selfViewSettingsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$selfViewSettingsHash();

  @$internal
  @override
  SelfViewSettings create() => SelfViewSettings();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SelfViewState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SelfViewState>(value),
    );
  }
}

String _$selfViewSettingsHash() => r'781af76d0af4f285d78b71f92ce62e0bed76d0bb';

abstract class _$SelfViewSettings extends $Notifier<SelfViewState> {
  SelfViewState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<SelfViewState, SelfViewState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SelfViewState, SelfViewState>,
              SelfViewState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
