import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/constants/prelims_countdown.dart';
import '../../../core/constants/subject_constants.dart';
import '../../../core/providers/prelims_date_provider.dart';
import '../../../core/providers/user_database_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../shared/widgets/app_toast.dart';
import '../../home/providers/home_practice_providers.dart';
import '../../practice_tests/data/practice_demo_seed.dart';
import '../../practice_tests/providers/practice_catalog_provider.dart';
import '../../practice_tests/providers/practice_subject_insights_provider.dart';

/// Admin tools to fill Stats with sample practice answers, or wipe them.
class PracticeSeedAdminScreen extends ConsumerStatefulWidget {
  const PracticeSeedAdminScreen({super.key});

  @override
  ConsumerState<PracticeSeedAdminScreen> createState() =>
      _PracticeSeedAdminScreenState();
}

class _PracticeSeedAdminScreenState
    extends ConsumerState<PracticeSeedAdminScreen> {
  bool _busy = false;
  List<PracticeSeedSubjectResult>? _lastSeed;

  void _refreshSurfaces() {
    ref.invalidate(practiceCatalogProvider);
    ref.invalidate(practiceSubjectInsightsProvider);
    ref.invalidate(practiceTopicInsightsProvider);
    ref.invalidate(practiceAllSubjectsInsightsProvider);
    ref.invalidate(homeLastPracticedSubjectProvider);
    ref.invalidate(homeContinueSessionProvider);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) AppToast.showText(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _seed() => _run(() async {
    final prelims =
        ref.read(prelimsDateProvider).value ?? PrelimsCountdown.prelimsDate;
    final results = await seedPracticeConfidenceMix(
      ref.read(userDatabaseProvider),
      prelimsDate: prelims,
    );
    _refreshSurfaces();
    if (!mounted) return;
    setState(() => _lastSeed = results);
    final total = results.fold<int>(0, (sum, r) => sum + r.answered);
    AppToast.showText(
      context,
      'Seeded $total answers across ${results.length} subjects.',
    );
  });

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all practice data?'),
        content: const Text(
          'Deletes every test session, answer, topic and trap stat, and the '
          'revision queue on this device. Bookmarks and highlights stay. '
          'This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.wrong),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await clearPracticeData(ref.read(userDatabaseProvider));
      _refreshSurfaces();
      if (!mounted) return;
      setState(() => _lastSeed = null);
      AppToast.showText(context, 'All practice data cleared.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Seed practice data')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            _ActionCard(
              icon: Icons.science_outlined,
              accent: AppColors.primary,
              title: 'Seed practice answers',
              body:
                  'Answers $kPracticeSeedMinPerSubject–$kPracticeSeedMaxPerSubject '
                  'random practice-test questions in every subject, split evenly:',
              bullets: const [
                '25% confident correct',
                '25% confident mistakes',
                '25% guess mistakes',
                '25% accurate guesses',
              ],
              button: FilledButton.icon(
                onPressed: _busy ? null : _seed,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Seed now'),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            _ActionCard(
              icon: Icons.delete_sweep_outlined,
              accent: AppColors.wrong,
              title: 'Clear all data',
              body:
                  'Removes every local session, answer, topic and trap stat, '
                  'and the revision queue. Bookmarks and highlights stay.',
              button: OutlinedButton.icon(
                onPressed: _busy ? null : _clear,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.wrong,
                  side: const BorderSide(color: AppColors.wrong),
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Clear all data'),
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: AppSpacing.xl),
              const Center(child: CircularProgressIndicator()),
            ],
            if (_lastSeed != null && _lastSeed!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Last seed',
                style: AppTextStyles.label().copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final r in _lastSeed!)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          SubjectConstants.bySlug(r.subject)?.displayName ??
                              r.subject,
                          style: AppTextStyles.bodySm(),
                        ),
                      ),
                      Text(
                        '${r.answered} answers · ${r.sessions} tests',
                        style: AppTextStyles.caption().copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.icon,
    required this.accent,
    required this.title,
    required this.body,
    required this.button,
    this.bullets = const [],
  });

  final IconData icon;
  final Color accent;
  final String title;
  final String body;
  final List<String> bullets;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
          width: 0.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.25 : 0.12),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: accent),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyles.label().copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            body,
            style: AppTextStyles.bodySm().copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
          for (final b in bullets)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: AppSpacing.sm),
              child: Text(
                '•  $b',
                style: AppTextStyles.bodySm().copyWith(color: scheme.onSurface),
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
          button,
        ],
      ),
    );
  }
}
