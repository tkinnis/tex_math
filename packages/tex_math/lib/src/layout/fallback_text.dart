import '../display_list.dart';
import '../shared/layout_constants.dart';

/// Whether [codePoint] draws nothing by itself and only changes how the
/// characters around it are shaped: a joiner, a direction mark, a variation
/// selector or an invisible operator.
bool isInvisibleFormatCharacter(int codePoint) =>
    (codePoint >= 0x200B && codePoint <= 0x200F) ||
    (codePoint >= 0x202A && codePoint <= 0x202E) ||
    (codePoint >= 0x2060 && codePoint <= 0x2069) ||
    (codePoint >= 0xFE00 && codePoint <= 0xFE0F) ||
    codePoint == 0xFEFF ||
    (codePoint >= 0xE0100 && codePoint <= 0xE01EF);

/// Whether [codePoint] belongs to the character before it, so that the two are
/// drawn from one font.
bool joinsPreviousCharacter(int codePoint) =>
    isInvisibleFormatCharacter(codePoint) || _isCombiningMark(codePoint);

bool _isCombiningMark(int codePoint) =>
    (codePoint >= 0x0300 && codePoint <= 0x036F) ||
    (codePoint >= 0x1AB0 && codePoint <= 0x1AFF) ||
    (codePoint >= 0x1DC0 && codePoint <= 0x1DFF) ||
    (codePoint >= 0x20D0 && codePoint <= 0x20FF) ||
    (codePoint >= 0xFE20 && codePoint <= 0xFE2F);

/// Whether [codePoint] is a control code, which no font draws.
bool isControlCharacter(int codePoint) =>
    codePoint < 0x20 || (codePoint >= 0x7F && codePoint < 0xA0);

/// Whether [codePoint] is written from right to left.
bool isRightToLeft(int codePoint) =>
    (codePoint >= 0x0590 && codePoint <= 0x08FF) ||
    (codePoint >= 0xFB1D && codePoint <= 0xFDFF) ||
    (codePoint >= 0xFE70 && codePoint <= 0xFEFE) ||
    (codePoint >= 0x10800 && codePoint <= 0x10FFF) ||
    (codePoint >= 0x1E800 && codePoint <= 0x1EFFF);

/// The width in ems that layout reserves for [run] when nothing measures it.
///
/// As in MathJax without a browser, an ideograph or another full-width
/// character is one em wide and any other character 0.6 em. A mark or format
/// character that joins the one before it adds nothing.
double estimateTextRunWidthEm(TexMathTextRun run) {
  double width = 0.0;
  for (final int codePoint in run.text.runes) {
    if (joinsPreviousCharacter(codePoint)) {
      continue;
    }
    width += _isFullWidth(codePoint)
        ? LayoutDefaults.fullWidthTextAdvanceEm
        : LayoutDefaults.textAdvanceEm;
  }
  return width;
}

bool _isFullWidth(int codePoint) =>
    (codePoint >= 0x1100 && codePoint <= 0x115F) ||
    codePoint == 0x2329 ||
    codePoint == 0x232A ||
    (codePoint >= 0x2E80 && codePoint <= 0x303E) ||
    (codePoint >= 0x3040 && codePoint <= 0x3247) ||
    (codePoint >= 0x3250 && codePoint <= 0x4DBF) ||
    (codePoint >= 0x4E00 && codePoint <= 0xA4C6) ||
    (codePoint >= 0xA960 && codePoint <= 0xA97C) ||
    (codePoint >= 0xAC00 && codePoint <= 0xD7A3) ||
    (codePoint >= 0xF900 && codePoint <= 0xFAFF) ||
    (codePoint >= 0xFE10 && codePoint <= 0xFE19) ||
    (codePoint >= 0xFE30 && codePoint <= 0xFE6B) ||
    (codePoint >= 0xFF01 && codePoint <= 0xFF60) ||
    (codePoint >= 0xFFE0 && codePoint <= 0xFFE6) ||
    (codePoint >= 0x1B000 && codePoint <= 0x1B001) ||
    (codePoint >= 0x1F200 && codePoint <= 0x1F251) ||
    (codePoint >= 0x20000 && codePoint <= 0x3FFFD);
