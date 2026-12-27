/// Centralized default constants and TeX layout ratios used when an expression
/// or sub-element specifies implicit dimensions rather than direct glyph kerns.
abstract final class LayoutDefaults {
  /// Default script scale factor (`0.70`) when `MathConstants` leaves
  /// `scriptPercentScaleDown` at zero.
  static const double scriptScaleRatio = 0.70;

  /// Default script-script scale factor (`0.50`) when `MathConstants` leaves
  /// `scriptScriptPercentScaleDown` at zero.
  static const double scriptScriptScaleRatio = 0.50;

  /// TeX `\big`/`\Big`/`\bigg`/`\Bigg` optical height factor (`1.2 / 0.85`).
  static const double bigDelimiterScaleRatio = 1.2 / 0.85;

  /// TeX Appendix G `\delimiterfactor` ratio (`901 / 1000`).
  static const double delimiterFactorRatio = 0.901;

  /// TeX Appendix G `\delimitershortfall` in ems (`0.5em`).
  static const double delimiterShortfallEm = 0.5;

  /// Fallback x-height ratio in ems when `OS/2.sxHeight` is zero or negative.
  static const double fallbackXHeightEm = 0.431;

  /// Fallback stroke rule thickness ratio in ems when `fractionRuleThickness`
  /// is non-positive.
  static const double fallbackRuleThicknessEm = 0.04;

  /// Fraction horizontal overhang past inner box edges.
  static const double fractionRuleOverhangEm = 0.12;

  /// Bevelled fraction diagonal slant clearance in ems.
  static const double bevelledFractionClearanceEm = 0.15;

  /// Radical left index upward fraction of radical box height.
  static const double radicalIndexRaiseRatio = 0.6;

  /// Matrix/array inter-column gap (`1.0em`).
  static const double arrayColumnGapEm = 1.0;

  /// Compact `smallmatrix` inter-column gap (`0.333em`).
  static const double smallMatrixColumnGapEm = 1.0 / 3.0;

  /// Minimum baseline spacing multiplier between matrix rows (`1.2em`).
  static const double matrixRowBaselineSpacingEm = 1.2;

  /// Compact `smallmatrix` baseline spacing (`0.95em`).
  static const double smallMatrixRowBaselineSpacingEm = 0.95;

  /// Least height of each line in a formula broken by `\\` (`0.75em`).
  static const double lineHeightEm = 0.75;

  /// Least depth of each line in a formula broken by `\\` (`0.25em`).
  static const double lineDepthEm = 0.25;

  /// Space between two lines of a formula broken by `\\` (`0.2em`).
  static const double lineSpacingEm = 0.2;

  /// Matrix vertical padding added around top/bottom rows (`0.1em`).
  static const double matrixVerticalPaddingEm = 0.1;

  /// Length of a dash in `:` and `\hdashline` table rules, and of the gap after
  /// it (`0.14em`).
  static const double tableRuleDashEm = 0.14;

  /// Height of the invisible `\strut` above the baseline (`0.86em`).
  static const double strutHeightEm = 0.86;

  /// Depth of the invisible `\strut` below the baseline (`0.3em`).
  static const double strutDepthEm = 0.3;

  /// Height of a run of text that the math font lacks (`0.75em`).
  static const double textRunHeightEm = 0.75;

  /// Depth of a run of text that the math font lacks (`0.2em`).
  static const double textRunDepthEm = 0.2;

  /// Estimated advance of a full-width character that the math font lacks.
  static const double fullWidthTextAdvanceEm = 1.0;

  /// Estimated advance of any other character that the math font lacks.
  static const double textAdvanceEm = 0.6;

  /// Double rule separation width multiplier relative to single rule thickness.
  static const double doubleRuleGapMultiplier = 3.0;

  /// Double rule total footprint width multiplier relative to single rule thickness.
  static const double doubleRuleTotalWidthMultiplier = 4.0;

  /// Minimum equation number tag separation in ems.
  static const double equationTagGapEm = 1.0;

  /// Cancellation diagonal slash overshoot (`0.1em`).
  static const double cancelOverhangEm = 0.1;

  /// Default `\enclose` padding in ems (`0.22em`).
  static const double enclosePaddingEm = 0.22;

  /// Default `\fbox` / `\boxed` padding in ems (`0.25em`).
  static const double fboxPaddingEm = 0.25;

  /// `\bbox` border rule width ratio when `border` specifies no thickness.
  static const double bboxDefaultBorderEm = 0.05;

  /// Least width of a horizontal arrow in a `CD` diagram (`2.75em`).
  static const double cdMinArrowWidthEm = 2.75;

  /// Least height of a vertical arrow in a `CD` diagram (`1.75em`).
  static const double cdMinArrowHeightEm = 1.75;

  /// How much longer than its label a horizontal arrow of a `CD` diagram is, in
  /// ems of the label (`0.67em`).
  static const double cdLabelPaddingEm = 0.67;

  /// Gap between the rows and between the columns of a `CD` diagram (`0.5em`).
  static const double cdGapEm = 0.5;

  /// Least height of a row of objects in a `CD` diagram (`0.75em`).
  static const double cdRowHeightEm = 0.75;

  /// Least height of a row whose objects are joined by arrows (`0.85em`).
  static const double cdJoinedRowHeightEm = 0.85;

  /// Least depth of a row of objects in a `CD` diagram (`0.25em`).
  static const double cdRowDepthEm = 0.25;

  /// Prooftree inference rule horizontal padding (`0.2em`).
  static const double prooftreePaddingEm = 0.2;

  /// Prooftree minimum inference vertical gap (`0.15em`).
  static const double prooftreeVerticalGapEm = 0.15;
}
