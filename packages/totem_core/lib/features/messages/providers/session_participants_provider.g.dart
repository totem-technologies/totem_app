// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_participants_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SessionParticipants)
final sessionParticipantsProvider = SessionParticipantsFamily._();

final class SessionParticipantsProvider
    extends $NotifierProvider<SessionParticipants, SessionParticipantsState> {
  SessionParticipantsProvider._({
    required SessionParticipantsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'sessionParticipantsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$sessionParticipantsHash();

  @override
  String toString() {
    return r'sessionParticipantsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  SessionParticipants create() => SessionParticipants();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionParticipantsState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionParticipantsState>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is SessionParticipantsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$sessionParticipantsHash() =>
    r'9efd621cbc50f3668d12443a8ac71ea70e323e82';

final class SessionParticipantsFamily extends $Family
    with
        $ClassFamilyOverride<
          SessionParticipants,
          SessionParticipantsState,
          SessionParticipantsState,
          SessionParticipantsState,
          String
        > {
  SessionParticipantsFamily._()
    : super(
        retry: null,
        name: r'sessionParticipantsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  SessionParticipantsProvider call(String sessionSlug) =>
      SessionParticipantsProvider._(argument: sessionSlug, from: this);

  @override
  String toString() => r'sessionParticipantsProvider';
}

abstract class _$SessionParticipants
    extends $Notifier<SessionParticipantsState> {
  late final _$args = ref.$arg as String;
  String get sessionSlug => _$args;

  SessionParticipantsState build(String sessionSlug);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<SessionParticipantsState, SessionParticipantsState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SessionParticipantsState, SessionParticipantsState>,
              SessionParticipantsState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
