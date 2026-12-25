import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/domain/entities/session_result.dart';
import 'session_summary_compact.dart';

/// Post-test session summary (compact layout for all sessions).
///
/// Must be given a bounded height; the summary fits itself to it.
class SessionSummaryCoachContent extends ConsumerWidget {
  const SessionSummaryCoachContent({
    super.key,
    required this.sessionId,
    required this.result,
    required this.displaySubjectName,
    this.leading = const [],
  });

  final String sessionId;
  final SessionResult result;
  final String displaySubjectName;
  final List<Widget> leading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SessionSummaryCompactView(
      sessionId: sessionId,
      result: result,
      displaySubjectName: displaySubjectName,
      leading: leading,
    );
  }
}
