import 'package:flutter/material.dart';

import '../../core/constants/subject_constants.dart';

/// Renders a custom bundled subject icon tinted to [color] when [subjectSlug]
/// matches a known [SubjectDefinition], falling back to [fallbackIcon].
class SubjectIcon extends StatelessWidget {
  const SubjectIcon({
    super.key,
    required this.subjectSlug,
    required this.color,
    this.fallbackIcon = Icons.school_outlined,
    this.size = 32,
  });

  final String subjectSlug;
  final Color color;
  final IconData fallbackIcon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final def = SubjectConstants.bySlug(subjectSlug);
    if (def == null) {
      return Icon(fallbackIcon, size: size, color: color);
    }
    return Image.asset(
      def.iconAssetPath,
      width: size,
      height: size,
      color: color,
      colorBlendMode: BlendMode.srcIn,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, _, _) =>
          Icon(def.materialIcon, size: size, color: color),
    );
  }
}
