import 'package:flutter/material.dart';

import 'package:upsc_wars/core/parsers/question_stem_formatter.dart';
import 'package:upsc_wars/shared/widgets/selectable_copy_search_text.dart';

/// Question stem with a bold opening line, statement lists laid out as
/// hanging-indent rows, and a bold closing prompt. A single-line stem is
/// bold as a whole.
class QuestionStemText extends StatelessWidget {
  const QuestionStemText(this.data, {super.key, this.style});

  final String data;
  final TextStyle? style;

  static const double _blockGap = 10;
  static const double _itemGap = 6;

  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    final blocks = QuestionStemFormatter.format(data);
    if (blocks == null) {
      return SelectableCopySearchText(
        QuestionStemFormatter.repairSplitNumbers(data),
        style: base.copyWith(fontWeight: FontWeight.w700),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (i > 0) const SizedBox(height: _blockGap),
          switch (blocks[i]) {
            StemParagraph(:final text, :final emphasized) =>
              SelectableCopySearchText(
                text,
                style: emphasized
                    ? base.copyWith(fontWeight: FontWeight.w700)
                    : base,
              ),
            StemList(:final style, :final items) => _StemListView(
              style: style,
              items: items,
              base: base,
            ),
          },
        ],
      ],
    );
  }
}

class _StemListView extends StatelessWidget {
  const _StemListView({
    required this.style,
    required this.items,
    required this.base,
  });

  final StemListStyle style;
  final List<StemListItem> items;
  final TextStyle base;

  @override
  Widget build(BuildContext context) {
    final labelStyle = base.copyWith(fontWeight: FontWeight.w700);

    if (style == StemListStyle.statement) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: QuestionStemText._blockGap),
            Text(items[i].label, style: labelStyle),
            if (items[i].text.isNotEmpty)
              SelectableCopySearchText(items[i].text, style: base),
          ],
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Table(
        columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
        defaultVerticalAlignment: TableCellVerticalAlignment.top,
        children: [
          for (var i = 0; i < items.length; i++)
            TableRow(
              children: [
                Padding(
                  padding: EdgeInsets.only(
                    right: 10,
                    bottom: i == items.length - 1
                        ? 0
                        : QuestionStemText._itemGap,
                  ),
                  child: Text(items[i].label, style: labelStyle),
                ),
                Padding(
                  padding: EdgeInsets.only(
                    bottom: i == items.length - 1
                        ? 0
                        : QuestionStemText._itemGap,
                  ),
                  child: SelectableCopySearchText(items[i].text, style: base),
                ),
              ],
            ),
        ],
      ),
    );
  }
}
