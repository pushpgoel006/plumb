import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// Text from the coach, laid out: paragraphs, "• " bullets (a short label
/// before a colon, like "Win:", is set in bold), and markdown tables
/// ("| a | b |" rows) drawn as real tables.
class CoachText extends StatelessWidget {
  const CoachText(this.text, {super.key, this.style});
  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? AppType.body;
    final blocks = <Widget>[];
    final lines = text.split('\n');
    var i = 0;
    while (i < lines.length) {
      final line = lines[i].trim();
      if (line.startsWith('|')) {
        final rows = <List<String>>[];
        while (i < lines.length && lines[i].trim().startsWith('|')) {
          final cells = _cells(lines[i]);
          // Skip the "|---|---|" line under the header.
          if (!cells.every((c) => RegExp(r'^:?-{2,}:?$').hasMatch(c))) rows.add(cells);
          i++;
        }
        if (rows.isNotEmpty) blocks.add(_Table(rows: rows, style: base));
        continue;
      }
      if (line.isEmpty) {
        i++;
        continue;
      }
      if (line.startsWith('• ') || line.startsWith('- ')) {
        blocks.add(_bullet(line.substring(2).trim(), base));
      } else {
        blocks.add(Text(line, style: base));
      }
      i++;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (n, b) in blocks.indexed) ...[if (n > 0) const SizedBox(height: Space.s), b],
      ],
    );
  }

  static List<String> _cells(String row) {
    var r = row.trim();
    if (r.startsWith('|')) r = r.substring(1);
    if (r.endsWith('|')) r = r.substring(0, r.length - 1);
    return [for (final c in r.split('|')) c.trim()];
  }

  Widget _bullet(String body, TextStyle base) {
    // "Win: kept every session…" → bold "Win:".
    final m = RegExp(r'^([A-Z][A-Za-z ]{1,14}):\s+(.*)$').firstMatch(body);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 9, right: Space.s),
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: Palette.accent2, shape: BoxShape.circle),
          ),
        ),
        Expanded(
          child: m == null
              ? Text(body, style: base)
              : Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${m[1]}: ',
                        style: base.copyWith(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(text: m[2]),
                    ],
                  ),
                  style: base,
                ),
        ),
      ],
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.rows, required this.style});
  final List<List<String>> rows;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final width = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
    final small = style.copyWith(fontSize: (style.fontSize ?? 16) - 2);
    return ClipRRect(
      borderRadius: BorderRadius.circular(Radii.inner),
      child: Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        columnWidths: {0: const FlexColumnWidth(1.4)},
        children: [
          for (final (n, r) in rows.indexed)
            TableRow(
              decoration: BoxDecoration(
                color: n == 0
                    ? Palette.accent2.withValues(alpha: 0.18)
                    : n.isOdd
                    ? Palette.inset.withValues(alpha: 0.5)
                    : null,
              ),
              children: [
                for (var c = 0; c < width; c++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: Space.s, vertical: 6),
                    child: Text(
                      c < r.length ? r[c] : '',
                      style: n == 0 ? small.copyWith(fontWeight: FontWeight.w700) : small,
                      textAlign: c == 0 ? TextAlign.left : TextAlign.right,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
