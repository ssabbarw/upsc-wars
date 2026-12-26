// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'home_page_video_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Null when RC is empty or has no playable source. Home then hides the
/// Understand UPSC Wars video card.

@ProviderFor(homePageVideoPayload)
final homePageVideoPayloadProvider = HomePageVideoPayloadProvider._();

/// Null when RC is empty or has no playable source. Home then hides the
/// Understand UPSC Wars video card.

final class HomePageVideoPayloadProvider
    extends
        $FunctionalProvider<
          AsyncValue<HomePageVideoPayload?>,
          HomePageVideoPayload?,
          FutureOr<HomePageVideoPayload?>
        >
    with
        $FutureModifier<HomePageVideoPayload?>,
        $FutureProvider<HomePageVideoPayload?> {
  /// Null when RC is empty or has no playable source. Home then hides the
  /// Understand UPSC Wars video card.
  HomePageVideoPayloadProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homePageVideoPayloadProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homePageVideoPayloadHash();

  @$internal
  @override
  $FutureProviderElement<HomePageVideoPayload?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<HomePageVideoPayload?> create(Ref ref) {
    return homePageVideoPayload(ref);
  }
}

String _$homePageVideoPayloadHash() =>
    r'2bd75e731ee160c22cde0dd450247ad85bdcc3bd';

@ProviderFor(homePageVideoVisible)
final homePageVideoVisibleProvider = HomePageVideoVisibleProvider._();

final class HomePageVideoVisibleProvider
    extends
        $FunctionalProvider<
          AsyncValue<HomePageVideoPayload?>,
          HomePageVideoPayload?,
          FutureOr<HomePageVideoPayload?>
        >
    with
        $FutureModifier<HomePageVideoPayload?>,
        $FutureProvider<HomePageVideoPayload?> {
  HomePageVideoVisibleProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homePageVideoVisibleProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homePageVideoVisibleHash();

  @$internal
  @override
  $FutureProviderElement<HomePageVideoPayload?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<HomePageVideoPayload?> create(Ref ref) {
    return homePageVideoVisible(ref);
  }
}

String _$homePageVideoVisibleHash() =>
    r'b4bce1ef75c9ced3f67abb081ca09c638274c39b';
