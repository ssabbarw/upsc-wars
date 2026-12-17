import 'package:flutter/material.dart';

/// Champion, silver, and bronze marks from the Daily War badge set.
///
/// The source art is a point-down hex (`960×1096`) with a transparent field.
class DailyCaPodiumMedal extends StatelessWidget {
  const DailyCaPodiumMedal({super.key, required this.place, this.width = 48});

  /// 1, 2, or 3. Any other place paints nothing.
  final int place;
  final double width;

  static const _assets = <int, String>{
    1: 'assets/images/daily_war/badges/rank-1-champion.png',
    2: 'assets/images/daily_war/badges/rank-2-silver.png',
    3: 'assets/images/daily_war/badges/rank-3-bronze.png',
  };

  static const _labels = <int, String>{1: 'Champion', 2: 'Silver', 3: 'Bronze'};

  /// Height / width of the badge artwork.
  static const aspect = 1096 / 960;

  /// Largest mark that still sits inside one of three equal columns.
  static double widthForColumn({
    required double columnWidth,
    required double cap,
  }) {
    if (!columnWidth.isFinite || columnWidth <= 0) return cap;
    final room = columnWidth * 0.9;
    return room < cap ? room : cap;
  }

  @override
  Widget build(BuildContext context) {
    final asset = _assets[place];
    final height = width * aspect;
    if (asset == null) return SizedBox(width: width, height: height);
    return Image.asset(
      asset,
      width: width,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      semanticLabel: _labels[place],
    );
  }
}
