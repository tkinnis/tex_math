import 'package:flutter/painting.dart';
import 'package:tex_math/tex_math.dart';

/// Font size at which text runs are measured. Some platform fonts space their
/// letters by size, so this is a size that formulas are read at.
const double _measuringFontSize = 16.0;

/// Builds a laid-out [TextPainter] for [run] in the platform's own fonts. The
/// caller disposes it.
TextPainter buildTextRunPainter(
  TexMathTextRun run, {
  required double fontSize,
  Color? color,
}) {
  return TextPainter(
    text: TextSpan(
      text: run.text,
      style: TextStyle(
        color: color,
        fontSize: fontSize,
        fontWeight: run.isBold ? FontWeight.bold : FontWeight.normal,
        fontStyle: run.isItalic ? FontStyle.italic : FontStyle.normal,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
}

/// Measures text that the math font has no glyphs for in the fonts that
/// `TexMathDisplayPainter` draws it with.
///
/// Pass it as `measureText` when laying out a formula with [TexMathEngine] for
/// `TexMath.displayList`. The other `TexMath` constructors and
/// `TexMathIsolateLayouter` measure by themselves. It needs the UI isolate.
double measureTexMathTextRun(TexMathTextRun run) {
  final TextPainter painter = buildTextRunPainter(
    run,
    fontSize: _measuringFontSize,
  );
  try {
    return painter.width / _measuringFontSize;
  } finally {
    painter.dispose();
  }
}

/// Whether [list] holds text drawn in the platform's fonts.
bool hasTextRuns(DisplayList list) =>
    list.items.any((DisplayItem item) => item is TextItem);
