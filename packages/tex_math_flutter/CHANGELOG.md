## 0.2.0

`TexMath` draws text such as Chinese in the platform's fonts, and draws the formulas that `tex_math` `0.2.0` fixes. That package's [changelog](https://pub.dev/packages/tex_math/changelog) lists them.

### Breaking Changes

- The sealed `DisplayItem`, which this package exports, has a new case: `TextItem`, for text that the math font has no glyphs for. Add `case TextItem():` to each `switch` over display items.
- Some formulas that 0.1.0 drew are refused, and are shown by `TexMathErrorWidget` or your `errorBuilder`. The common ones are `\colorbox{yellow}{x^2}`, which needs dollars (`\colorbox{yellow}{$x^2$}`), and `\limits` after something that is not an operator.
- The size of many formulas changes, because their spacing or their rows are fixed. If you have golden images of formulas, check them and record them again.

### New Features

- Text that the math font has no glyphs for is measured and drawn in the platform's fonts, by `TexMath`, `TexMathSpan`, and `TexMathIsolateLayouter`: `TexMath(r'\text{损失函数} = -\sum_i y_i \log p_i')`. `TexMath` measures it again when those fonts change, for example when a web font finishes loading. ([#5](https://github.com/tkinnis/tex_math/issues/5))
- `measureTexMathTextRun` measures such text for a formula you lay out yourself: `engine.render(source, measureText: measureTexMathTextRun)`.
- `TexMathIsolateLayouter.evictMeasuredText` and `TexMathPathCache.clearTextPainters` drop what depends on the platform's fonts. Call `evictMeasuredText` when those fonts change if you use a `TexMathIsolateLayouter` without a `TexMath` widget.

### Fixes

- Selecting and copying a formula covers the commands inside an operator name and the content of `\mathop{...}`.
- The imports of `package:flutter/material.dart` pass the analyzer of Flutter 3.50 without a deprecation warning. Flutter 3.32 and later are supported, as before.

### Documentation

- The README and the API manual link to pub.dev and show the install command.

## 0.1.0

- Initial release of `TexMath` and `TexMathSpan` widgets with `TexMathTheme` / Material `ColorScheme` inheritance, bundled `NewCMMath-Regular.otf` (`8.1.1`) font asset loading (`TexMathFontBundle`), unified `(fontSignature, glyphId)` `TexMathPathCache` (including synthetic `glyphId == 0` stroke isolation), `TexMathOverflow` baseline-preserving policies, `SelectionArea` AST copy-as-LaTeX support, spoken-text `Semantics`, and `TexMathErrorWidget` span/position diagnostics.
- Interactive `\href` link tap callbacks (`onLinkTap` on `TexMath` and `TexMathSpan`) with hover pointer cursor feedback while preserving `SelectionArea` drag selection, plus re-exported `TexMathTagMode` and `AnchorItem`.
- Persistent worker-isolate layout and off-thread font decoding (`TexMathIsolateLayouter` and `TexMathFontBundle`) on native platforms with seamless conditional-import Web/Wasm fallbacks across all 6 Flutter platforms.
