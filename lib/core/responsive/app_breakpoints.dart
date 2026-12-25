import 'package:flutter/material.dart';

/// Width thresholds for responsive layouts.
abstract final class AppBreakpoints {
  /// Small tablet and above (600px+): switch to NavigationRail, wider cards.
  static const double tablet = 600;

  /// Large tablet (900px+): extend NavigationRail labels.
  static const double largeTablet = 900;

  /// Width of the collapsed question-number strip on the left in landscape.
  static const double paletteStripWidth = 56;

  /// Width of the expanded question grid overlay panel in landscape.
  static const double dockedPaletteWidth = 320;

  /// Max width for a single reading column (question + options) on tablets.
  static const double readingMaxWidth = 760;

  /// Max width for a row of navigation buttons (Prev / Next) on tablets.
  static const double buttonRowMaxWidth = 560;

  /// Tablet-class device regardless of orientation (matches rotation policy).
  static bool isTabletSize(Size size) => size.shortestSide >= tablet;

  /// Tablet held in landscape: test screens split question and options.
  static bool isLandscapeTablet(Size size) =>
      isTabletSize(size) && size.width > size.height;

  /// Tablet held in portrait.
  static bool isPortraitTablet(Size size) =>
      isTabletSize(size) && size.height >= size.width;

  /// Returns grid column count based on available layout width from LayoutBuilder.
  static int gridColumns(double availableWidth) {
    if (availableWidth >= 750) return 4;
    if (availableWidth >= 520) return 3;
    return 2;
  }

  /// Horizontal padding to center content on push-route screens (full-screen).
  /// Shell-branch screens (Home, Progress, Games) are already narrowed by the
  /// NavigationRail and should not use this.
  static EdgeInsets fullScreenHPadding(double screenWidth) {
    if (screenWidth >= 1100) {
      return EdgeInsets.symmetric(horizontal: (screenWidth - 1000) / 2);
    }
    if (screenWidth >= 720) {
      return const EdgeInsets.symmetric(horizontal: 48);
    }
    return EdgeInsets.zero;
  }
}

extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.sizeOf(this).width;
  bool get isTablet => MediaQuery.sizeOf(this).width >= AppBreakpoints.tablet;
  bool get isLargeTablet =>
      MediaQuery.sizeOf(this).width >= AppBreakpoints.largeTablet;
  bool get isTabletDevice =>
      AppBreakpoints.isTabletSize(MediaQuery.sizeOf(this));
  bool get isLandscapeTablet =>
      AppBreakpoints.isLandscapeTablet(MediaQuery.sizeOf(this));
  bool get isPortraitTablet =>
      AppBreakpoints.isPortraitTablet(MediaQuery.sizeOf(this));
}
