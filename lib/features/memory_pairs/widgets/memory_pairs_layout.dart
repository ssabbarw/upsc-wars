import 'package:flutter/material.dart';

import '../../../core/responsive/app_breakpoints.dart';

/// Landscape tablet Memory Pairs layouts match the rest of the tablet work:
/// landscape tablet and at least [AppBreakpoints.largeTablet] wide.
bool memoryPairsLandscapeTablet(Size size) =>
    AppBreakpoints.isLandscapeTablet(size) &&
    size.width >= AppBreakpoints.largeTablet;

double memoryPairsRailWidth(double screenWidth) =>
    screenWidth >= 1100 ? 340.0 : 300.0;
