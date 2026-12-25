import 'package:flutter/material.dart';

import 'package:upsc_wars/core/deep_link/shared_session_firestore.dart';
import 'package:upsc_wars/core/theme/app_colors.dart';
import 'package:upsc_wars/core/theme/app_radius.dart';
import 'package:upsc_wars/core/theme/app_spacing.dart';
import 'package:upsc_wars/core/theme/app_text_styles.dart';
import '../../l10n/l10n.dart';
import '../../shared/widgets/en_hi_language_toggle.dart';

/// Result of the colorful shared-test landing (name + Top 5 leaderboard).
class SharedTestIntroOutcome {
  const SharedTestIntroOutcome({required this.participantName});

  final String participantName;
}

String capitalizeShareDisplayName(String raw) {
  final s = raw.trim();
  if (s.isEmpty) return '';
  final parts = s.split(RegExp(r'\s+')).where((e) => e.isNotEmpty);
  return parts
      .map((w) {
        final lower = w.toLowerCase();
        if (lower.length == 1) return lower.toUpperCase();
        return '${lower[0].toUpperCase()}${lower.substring(1)}';
      })
      .join(' ');
}

/// Name entry + green Top-5 leaderboard. Same landing as the web player.
Future<SharedTestIntroOutcome?> showSharedTestIntroSheet({
  required BuildContext context,
  required String sharedBy,
  required String subject,
  String? topic,
  required int questionCount,
  required List<SharedLeaderboardEntry> leaderboard,
  String initialName = '',
  bool dismissible = false,
  String? language,
  ValueChanged<String>? onLanguageChanged,
}) {
  return showModalBottomSheet<SharedTestIntroOutcome>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    isDismissible: dismissible,
    enableDrag: dismissible,
    builder: (ctx) => _SharedTestIntroSheetBody(
      sharedBy: sharedBy,
      subject: subject,
      topic: topic,
      questionCount: questionCount,
      leaderboard: leaderboard,
      initialName: initialName,
      dismissible: dismissible,
      language: language,
      onLanguageChanged: onLanguageChanged,
    ),
  );
}

class _SharedTestIntroSheetBody extends StatefulWidget {
  const _SharedTestIntroSheetBody({
    required this.sharedBy,
    required this.subject,
    required this.topic,
    required this.questionCount,
    required this.leaderboard,
    required this.initialName,
    required this.dismissible,
    this.language,
    this.onLanguageChanged,
  });

  final String sharedBy;
  final String subject;
  final String? topic;
  final int questionCount;
  final List<SharedLeaderboardEntry> leaderboard;
  final String initialName;
  final bool dismissible;
  final String? language;
  final ValueChanged<String>? onLanguageChanged;

  @override
  State<_SharedTestIntroSheetBody> createState() =>
      _SharedTestIntroSheetBodyState();
}

class _SharedTestIntroSheetBodyState extends State<_SharedTestIntroSheetBody> {
  late final TextEditingController _controller;
  String _validationError = '';
  late String _language = widget.language ?? 'en';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() {
        _validationError = appL10n.stNameHint;
      });
      return;
    }
    Navigator.pop(
      context,
      SharedTestIntroOutcome(participantName: capitalizeShareDisplayName(name)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topic = widget.topic?.trim() ?? '';
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.lg,
        ),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: isDark ? scheme.surfaceContainerHigh : scheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
            ),
          ),
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        context.l10n.stBefore,
                        style: AppTextStyles.h3().copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (widget.language != null &&
                        widget.onLanguageChanged != null) ...[
                      EnHiLanguageToggle(
                        language: _language,
                        onChanged: (v) {
                          setState(() => _language = v);
                          widget.onLanguageChanged!(v);
                        },
                        minHeight: 28,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                    if (widget.dismissible)
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                        tooltip: MaterialLocalizations.of(
                          context,
                        ).closeButtonTooltip,
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  context.l10n.stSharedWithYou(widget.sharedBy),
                  style: AppTextStyles.body().copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: _controller,
                  textInputAction: TextInputAction.done,
                  autofocus: _controller.text.trim().isEmpty,
                  decoration: InputDecoration(
                    labelText: context.l10n.cpYourName,
                    hintText: context.l10n.stEnterName,
                    errorText: _validationError.isEmpty
                        ? null
                        : _validationError,
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: AppColors.correct,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.emoji_events_rounded,
                            size: 18,
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            context.l10n.stTop5,
                            style: AppTextStyles.label().copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      if (widget.leaderboard.isEmpty)
                        Text(
                          context.l10n.stBeFirst,
                          style: AppTextStyles.bodySm().copyWith(
                            color: Colors.white.withValues(alpha: 0.82),
                          ),
                        )
                      else
                        for (
                          var i = 0;
                          i < widget.leaderboard.length && i < 5;
                          i++
                        )
                          Padding(
                            padding: const EdgeInsets.only(bottom: 6),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 30,
                                  child: Text(
                                    '#${i + 1}',
                                    style: AppTextStyles.caption().copyWith(
                                      color: Colors.white.withValues(
                                        alpha: 0.72,
                                      ),
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                Expanded(
                                  child: Text(
                                    widget.leaderboard[i].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTextStyles.bodySm().copyWith(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  '${widget.leaderboard[i].score.toStringAsFixed(1)}%',
                                  style: AppTextStyles.bodySm().copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                      color: isDark
                          ? AppColors.borderDark
                          : AppColors.borderLight,
                      width: 0.6,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.l10n.stAbout,
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurface,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        topic.isNotEmpty
                            ? context.l10n.stSubjectTopic(widget.subject, topic)
                            : context.l10n.stSubject(widget.subject),
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        context.l10n.stQuestions(widget.questionCount),
                        style: AppTextStyles.bodySm().copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                ElevatedButton(
                  onPressed: _submit,
                  child: Text(context.l10n.commonContinue),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
