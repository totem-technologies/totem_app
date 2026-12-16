// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_prompts_repository.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SessionPromptsRepository)
final sessionPromptsRepositoryProvider = SessionPromptsRepositoryProvider._();

final class SessionPromptsRepositoryProvider
    extends
        $NotifierProvider<SessionPromptsRepository, SessionPromptsRepository> {
  SessionPromptsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionPromptsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionPromptsRepositoryHash();

  @$internal
  @override
  SessionPromptsRepository create() => SessionPromptsRepository();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionPromptsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionPromptsRepository>(value),
    );
  }
}

String _$sessionPromptsRepositoryHash() =>
    r'd7c66b9fa6d8dc6a675bc513a490d1cdc75735d6';

abstract class _$SessionPromptsRepository
    extends $Notifier<SessionPromptsRepository> {
  SessionPromptsRepository build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<SessionPromptsRepository, SessionPromptsRepository>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SessionPromptsRepository, SessionPromptsRepository>,
              SessionPromptsRepository,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
