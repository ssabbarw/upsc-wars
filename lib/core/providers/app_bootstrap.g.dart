// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_bootstrap.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Runs after the first frame is painted so Android cold start is not blocked.
/// Ensures SharedPreferences, the question bank, date formatting, Firebase, and
/// analytics are ready before [_RootMaterialApp] mounts, while deferring slow
/// network/background work (anonymous auth, WorkManager, surfaces refresh).

@ProviderFor(appBootstrap)
final appBootstrapProvider = AppBootstrapProvider._();

/// Runs after the first frame is painted so Android cold start is not blocked.
/// Ensures SharedPreferences, the question bank, date formatting, Firebase, and
/// analytics are ready before [_RootMaterialApp] mounts, while deferring slow
/// network/background work (anonymous auth, WorkManager, surfaces refresh).

final class AppBootstrapProvider
    extends $FunctionalProvider<AsyncValue<void>, void, FutureOr<void>>
    with $FutureModifier<void>, $FutureProvider<void> {
  /// Runs after the first frame is painted so Android cold start is not blocked.
  /// Ensures SharedPreferences, the question bank, date formatting, Firebase, and
  /// analytics are ready before [_RootMaterialApp] mounts, while deferring slow
  /// network/background work (anonymous auth, WorkManager, surfaces refresh).
  AppBootstrapProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appBootstrapProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appBootstrapHash();

  @$internal
  @override
  $FutureProviderElement<void> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<void> create(Ref ref) {
    return appBootstrap(ref);
  }
}

String _$appBootstrapHash() => r'a99617399c3e7618d0a22767f3c2c75e8af41fed';
