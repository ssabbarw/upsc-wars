import 'package:flutter/material.dart';

import '../../core/constants/topic_icon_assets.dart';

/// Renders a custom bundled topic icon tinted to [color] when available,
/// falling back to [fallbackIcon] for topics without custom artwork yet.
class TopicIcon extends StatelessWidget {
  const TopicIcon({
    super.key,
    required this.topicKey,
    required this.color,
    required this.fallbackIcon,
    this.size = 24,
  });

  final String topicKey;
  final Color color;
  final IconData fallbackIcon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final assetPath = TopicIconAssets.assetPathFor(topicKey);
    if (assetPath == null) {
      return Icon(fallbackIcon, size: size, color: color);
    }
    return Image.asset(
      assetPath,
      width: size,
      height: size,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) => Icon(fallbackIcon, size: size, color: color),
    );
  }
}
