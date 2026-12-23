// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_direct_panel_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(SessionDirectPanel)
final sessionDirectPanelProvider = SessionDirectPanelProvider._();

final class SessionDirectPanelProvider
    extends $NotifierProvider<SessionDirectPanel, SessionDirectPanelState> {
  SessionDirectPanelProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionDirectPanelProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionDirectPanelHash();

  @$internal
  @override
  SessionDirectPanel create() => SessionDirectPanel();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionDirectPanelState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionDirectPanelState>(value),
    );
  }
}

String _$sessionDirectPanelHash() =>
    r'3dd1882c514b4af62c031114d67417a30ca7e913';

abstract class _$SessionDirectPanel extends $Notifier<SessionDirectPanelState> {
  SessionDirectPanelState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref as $Ref<SessionDirectPanelState, SessionDirectPanelState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<SessionDirectPanelState, SessionDirectPanelState>,
              SessionDirectPanelState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
