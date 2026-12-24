import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Single source of truth for the UPSC subjects (order, slugs, names, icons, colors).
class SubjectDefinition {
  const SubjectDefinition({
    required this.slug,
    required this.displayName,
    required this.materialIcon,
    required this.iconAssetPath,
    required this.accentColor,
  });

  final String slug;
  final String displayName;
  final IconData materialIcon;
  final String iconAssetPath;
  final Color accentColor;
}

abstract final class SubjectConstants {
  SubjectConstants._();

  /// Subject order aligned with shipped question bank data.
  static const List<SubjectDefinition> ordered = [
    SubjectDefinition(
      slug: 'Ancient History',
      displayName: 'Ancient History',
      materialIcon: Icons.history_edu_outlined,
      iconAssetPath: 'assets/images/subjects/ancient_history.png',
      accentColor: AppColors.subjectAncientHistory,
    ),
    SubjectDefinition(
      slug: 'Medieval History',
      displayName: 'Medieval History',
      materialIcon: Icons.castle_outlined,
      iconAssetPath: 'assets/images/subjects/medieval_history.png',
      accentColor: AppColors.subjectMedievalHistory,
    ),
    SubjectDefinition(
      slug: 'Modern History',
      displayName: 'Modern History',
      materialIcon: Icons.account_balance_outlined,
      iconAssetPath: 'assets/images/subjects/modern_history.png',
      accentColor: AppColors.subjectModernHistory,
    ),
    SubjectDefinition(
      slug: 'Art and Culture',
      displayName: 'Art and Culture',
      materialIcon: Icons.palette_outlined,
      iconAssetPath: 'assets/images/subjects/art_and_culture.png',
      accentColor: AppColors.subjectArtAndCulture,
    ),
    SubjectDefinition(
      slug: 'Geography',
      displayName: 'Geography',
      materialIcon: Icons.public_outlined,
      iconAssetPath: 'assets/images/subjects/geography.png',
      accentColor: AppColors.subjectGeography,
    ),
    SubjectDefinition(
      slug: 'Economy',
      displayName: 'Economy',
      materialIcon: Icons.trending_up_outlined,
      iconAssetPath: 'assets/images/subjects/economy.png',
      accentColor: AppColors.subjectEconomy,
    ),
    SubjectDefinition(
      slug: 'Environment',
      displayName: 'Environment',
      materialIcon: Icons.park_outlined,
      iconAssetPath: 'assets/images/subjects/environment.png',
      accentColor: AppColors.subjectEnvironment,
    ),
    SubjectDefinition(
      slug: 'Polity',
      displayName: 'Polity',
      materialIcon: Icons.gavel_outlined,
      iconAssetPath: 'assets/images/subjects/polity.png',
      accentColor: AppColors.subjectPolity,
    ),
  ];

  static SubjectDefinition? bySlug(String slug) {
    for (final s in ordered) {
      if (s.slug == slug) return s;
    }
    final normalized = slug.trim().toLowerCase();
    for (final s in ordered) {
      if (s.slug.toLowerCase() == normalized) return s;
    }
    return null;
  }
}
