// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'recipients_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(Recipients)
final recipientsProvider = RecipientsFamily._();

final class RecipientsProvider
    extends $NotifierProvider<Recipients, RecipientsState> {
  RecipientsProvider._({
    required RecipientsFamily super.from,
    required String? super.argument,
  }) : super(
         retry: null,
         name: r'recipientsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$recipientsHash();

  @override
  String toString() {
    return r'recipientsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  Recipients create() => Recipients();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(RecipientsState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<RecipientsState>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is RecipientsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$recipientsHash() => r'57b7e1ebdc4fb1454c9f5ca25e737822e8eafec5';

final class RecipientsFamily extends $Family
    with
        $ClassFamilyOverride<
          Recipients,
          RecipientsState,
          RecipientsState,
          RecipientsState,
          String?
        > {
  RecipientsFamily._()
    : super(
        retry: null,
        name: r'recipientsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  RecipientsProvider call(String? search) =>
      RecipientsProvider._(argument: search, from: this);

  @override
  String toString() => r'recipientsProvider';
}

abstract class _$Recipients extends $Notifier<RecipientsState> {
  late final _$args = ref.$arg as String?;
  String? get search => _$args;

  RecipientsState build(String? search);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<RecipientsState, RecipientsState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<RecipientsState, RecipientsState>,
              RecipientsState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
