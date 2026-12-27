# ![tex_math](doc/images/tex_math_logo.svg)

[![pub: tex_math](https://img.shields.io/pub/v/tex_math?label=tex_math)](https://pub.dev/packages/tex_math) [![pub: tex_math_flutter](https://img.shields.io/pub/v/tex_math_flutter?label=tex_math_flutter)](https://pub.dev/packages/tex_math_flutter) [![CI](https://img.shields.io/github/actions/workflow/status/tkinnis/tex_math/ci.yml?branch=main&label=CI&logo=github)](https://github.com/tkinnis/tex_math/actions/workflows/ci.yml) [![Reference MathJax 4.1.3](https://img.shields.io/badge/reference-MathJax%204.1.3-7c3aed)](REFERENCE.md) [![Default Font NewCMMath 8.1.1](https://img.shields.io/badge/font-NewCMMath%208.1.1-0ea5e9)](REFERENCE.md) [![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

**`tex_math`** is a pure-Dart TeX math parser, OpenType math layout engine, and Flutter rendering suite aligned with MathJax `4.1.3` and JupyterLab math defaults. Every stage of parsing, font decoding, and geometric layout runs synchronously in Dart without a WebView or JavaScript runtime.

## Quick Start

### Pure Dart ([`tex_math`](https://pub.dev/packages/tex_math))

Install `tex_math` from pub.dev:

```bash
dart pub add tex_math
```

Load an OpenType math font from bytes and render a formula to standalone SVG, Presentation MathML, or spoken text:

```dart
import 'dart:io';
import 'package:tex_math/tex_math.dart';

void main() {
  final MathFont font = MathFont.fromBytes(
    File('packages/tex_math_flutter/assets/fonts/NewCMMath-Regular.otf')
        .readAsBytesSync(),
  );
  final TexMathEngine engine = TexMathEngine(font: font);
  final RenderResult result = engine.render(
    r'\int_0^\infty e^{-x^2}\,dx = \frac{\sqrt{\pi}}{2}',
  );

  print(result.toSvg(fontSize: 20.0));
  print(result.toMathMl());
  print(result.toSpokenText());
}
```

### Flutter ([`tex_math_flutter`](https://pub.dev/packages/tex_math_flutter))

Install `tex_math_flutter` from pub.dev:

```bash
flutter pub add tex_math_flutter
```

Drop `TexMath` or inline `TexMathSpan` directly into your widget tree—the bundled `NewCMMath-Regular.otf` font loads automatically off the UI thread:

```dart
import 'package:flutter/material.dart';
import 'package:tex_math_flutter/tex_math_flutter.dart';

Widget buildFormula() {
  return const TexMath(
    r'\frac{a + b}{c - d}',
    displayMode: TexMathDisplayMode.display,
    overflow: TexMathOverflow.scroll,
  );
}
```

## Rendered Examples

Every SVG below was generated directly in pure Dart by [`tool/generate_doc_images.dart`](https://github.com/tkinnis/tex_math/blob/main/tool/generate_doc_images.dart) using the bundled New Computer Modern Math font.

**Gaussian Integral** — Display limits, optical superscripts, stacked fractions, and stretchy square roots:

![Gaussian integral rendered by tex_math](doc/images/showcase_gaussian_integral.svg)

```tex
\int_{-\infty}^{\infty} e^{-\alpha x^2}\,dx = \sqrt{\frac{\pi}{\alpha}} \quad (\alpha > 0)
```

**Piecewise Cases** — Extensible left curly brace, multi-row alignment, and embedded text runs:

![Piecewise cases rendered by tex_math](doc/images/showcase_piecewise_cases.svg)

```tex
|x| = \begin{cases} x & \text{if } x \ge 0 \\ -x & \text{if } x < 0 \end{cases}
```

**Rotation Matrix** — Parenthesized matrix grid with named trigonometric operators and Greek symbols:

![Rotation matrix rendered by tex_math](doc/images/showcase_matrix_rotation.svg)

```tex
R(\theta) = \begin{pmatrix} \cos\theta & -\sin\theta \\ \sin\theta & \cos\theta \end{pmatrix}
```

**Nested Radical** — Multi-level fraction scaling beneath an automatically sized radical bar:

![Nested radical rendered by tex_math](doc/images/showcase_nested_radical.svg)

```tex
\sqrt{\frac{\frac{a}{b} + \frac{c}{d}}{\frac{e}{f} - \frac{g}{h}}}
```

**Chemical Equilibrium (`mhchem`)** — Stoichiometric coefficients, upright element formulas, and bidirectional reaction arrows:

![Chemical equilibrium rendered by tex_math](doc/images/showcase_chemistry.svg)

```tex
\ce{N2 + 3H2 <=> 2NH3}
```

**Reaction and Units** — Two rows without an environment, a label over a reaction arrow, and a unit with a raised power:

![Reaction and units rendered by tex_math](doc/images/showcase_reaction_units.svg)

```tex
\ce{CaCO3 ->[\Delta] CaO + CO2 ^} \\[6pt] \Delta H = \pu{178 kJ mol-1}
```

## Text, Rows, Boxes, and Chemistry

Beyond fractions, roots, and matrices, these are drawn as MathJax draws them:

| To draw | Write |
| :--- | :--- |
| Rows without an environment, 6pt apart | `a = b \\[6pt] c = d` |
| A name with commands in it, and a label under it | `\operatorname{arg\,min}_{\theta} L(\theta)`, `\underset{x}{\operatorname{argmin}}` |
| Dashed lines in a table | `\begin{array}{c:c} a & b \\ \hdashline c & d \end{array}` |
| A filled rule, and raised, lowered, or centred content | `\rule{2em}{0.5ex}`, `\raise 4pt {b}`, `\lower 4pt {c}`, `\vcenter{\frac{b}{c}}` |
| Mathematics in a coloured box, between dollars | `\colorbox{yellow}{$x^2$}` |
| A reaction with a label over its arrow, and a hydrate | `\ce{A ->[H2O] B}`, `\ce{CuSO4*5H2O}` |
| A quantity with its unit, and a unit as a fraction | `\pu{1.2e3 kJ mol-1}`, `\pu{kJ//mol}` |
| Text in another script | `\text{损失函数} = -\sum_i y_i \log p_i` |

Text in a script that the math font lacks, such as Chinese, is drawn in the platform's fonts by the Flutter widgets and in the viewer's serif font in SVG. The API manual describes [how its width is found](doc/API_MANUAL.md#text-outside-the-math-font) and [where chemistry differs from MathJax](doc/API_MANUAL.md#chemistry-and-units).

## Highlights

* **Pure-Dart Core Engine**: A deterministic five-stage pipeline tokenizes TeX, expands macros across all 42 MathJax packages, builds an immutable syntax tree, applies TeX Appendix G layout rules, and emits a flat display list with SVG, Presentation MathML, and spoken-text exporters. The core library depends strictly on `package:meta` with zero Flutter, DOM, or I/O imports.
* **OpenType Font & Variable Font Reader**: Reads OpenType math constants, glyph metrics, TrueType outlines, PostScript outlines with optional stem hinting, and variable font axes directly from in-memory bytes via `MathFont.fromBytes`.
* **Flutter Rendering Suite**: Provides `TexMath` and `TexMathSpan` widgets with baseline alignment inside rich text, zero-relayout theme updates via cached glyph paths, spoken-text accessibility labels, copy-as-LaTeX sub-expression selection, and a persistent background isolate layouter.
* **Safety Budgets & Hardening**: Bounds untrusted TeX inputs and font payloads using configurable `TexMathBudgets` limits, SFNT table validation, safe link URI allowlists, XML character filtering, and structured `TexMathError` exceptions.
* **Differential Verification & Studio**: Checked against a live MathJax `4.1.3` oracle across 401 corpus entries and inspectable interactively in the macOS Comparison Studio.

## Display Lists & Box Metrics

The layout engine produces a flat display list containing positioned glyph items, text that the math font lacks, horizontal and vertical rules, and semantic anchor points, measured in em units relative to the baseline. You can serialize any display list directly to standalone SVG XML or paint it on a Flutter canvas.

| Display List Sample (`\frac{a + b}{c - d}`) | Display Metrics Box Model (`\sum_{i=1}^{n} x_i`) |
| :---: | :---: |
| ![Display list sample rendered by tex_math](doc/images/display_list_sample.svg) | ![Display metrics box model diagram](doc/images/box_metrics_diagram.svg) |

## Workspace Packages

| Component | Path | Role |
| :--- | :--- | :--- |
| **`tex_math`** | [`packages/tex_math/`](packages/tex_math/README.md) · [pub.dev](https://pub.dev/packages/tex_math) | Pure-Dart TeX parser, OpenType math layout engine, and SVG / MathML / spoken-text exporters. |
| **`tex_math_flutter`** | [`packages/tex_math_flutter/`](packages/tex_math_flutter/README.md) · [pub.dev](https://pub.dev/packages/tex_math_flutter) | Flutter rendering widgets, glyph path cache, Material theming, selection, isolate layouter, and bundled font. |
| **Flutter Example** | [`packages/tex_math_flutter/example/`](https://github.com/tkinnis/tex_math/blob/main/packages/tex_math_flutter/example/lib/main.dart) | Standalone Flutter demo and 50-equation notebook showcasing theme switching, selection, and background layout. |
| **Comparison Studio** | [`studio/`](studio/README.md) | macOS desktop workbench comparing `tex_math`, MathJax `4.1.3`, and KaTeX `0.19.1` interactively. |
| **Reference & Coverage** | [`REFERENCE.md`](REFERENCE.md) · [`doc/COVERAGE.md`](doc/COVERAGE.md) | Pinned upstream targets, package tiers, and live corpus parity reports. |

## Comparison Studio

The macOS Comparison Studio (`studio/`) renders live expressions side by side across **`tex_math`**, the **MathJax `4.1.3`** reference oracle, and **KaTeX `0.19.1`** alongside a 401-case corpus browser, pixel-level RGBA diffing, an interactive curtain wipe, and lazy SVG, MathML, and spoken-text inspectors. See the [Comparison Studio Guide](doc/STUDIO_GUIDE.md) for setup, diff modes, and keyboard shortcuts.

![tex_math macOS Comparison Studio in Side-by-Side mode](doc/images/studio_side_by_side.png)

## Corpus Coverage & Native AOT Benchmarks

`tex_math` achieves **100.0% feature support** across all 42 MathJax packages tracked in [`doc/COVERAGE.md`](doc/COVERAGE.md): **360/360** valid corpus expressions render cleanly into vector layout and SVG output (`0` unsupported), and **41/41** invalid expressions are refused with the exact matching error class.

When comparing exact bounding boxes against MathJax 4.1.3, `Strict ±0.02em` acts as a diagnostic tolerance tracking verbatim agreement with MathJax's JavaScript `.tfm` font tables rather than a measure of broken features. Of the 266 expressions outside it (94/360 strict matches, 135/401 combined strict oracle matches), 137 differ only in font metrics, because `tex_math` reads authentic OpenType math tables from `NewCMMath-Regular.otf`—see [OpenType MATH Conformance](doc/ARCHITECTURE.md#opentype-math-conformance-vs-mathjax-4-js-fontdata-divergences) for details. The other 129 differ in more: the characters, the number of rules, or the size or position of a character. Many draw the same thing in another way, and some are layouts that MathJax sets differently. [`doc/COVERAGE.md`](doc/COVERAGE.md) counts them, and `corpus/expectations.json` names and pins each one.

| Tier | Rendered | Refused Match | Unsupported | Total | Supported | Strict ±0.02em* |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: |
| Tier 1 (Core TeX, AMS, Macros, Textmacros, Tag/ConfigMacros) | 142 | 0 | 0 | 142 | 100.0% | 49 / 142 (34.5%) |
| Tier 2 (JupyterLab Standard Extensions) | 110 | 0 | 0 | 110 | 100.0% | 29 / 110 (26.4%) |
| Tier 3 (Remaining MathJax 4 Extensions) | 35 | 0 | 0 | 35 | 100.0% | 6 / 35 (17.1%) |
| Stretchy (Delimiters, Radicals, Braces, Wide Accents) | 25 | 0 | 0 | 25 | 100.0% | 4 / 25 (16.0%) |
| Notebooks (Physics, Calculus, Linear Algebra, ML, Chemistry) | 25 | 0 | 0 | 25 | 100.0% | 0 / 25 (0.0%) |
| Drawings (Rows, Boxes, Operator Names, Labels, Chemical Arrows, Units) | 23 | 0 | 0 | 23 | 100.0% | 6 / 23 (26.1%) |
| Errors (Malformed Inputs & Macro/Delimiter Violations) | 0 | 41 | 0 | 41 | 100.0% | — |
| **Total** | **360** | **41** | **0** | **401** | **100.0%** | **94 / 360 (26.1%)** |

\* *Diagnostic `±0.02em` box parity vs. MathJax `.tfm` font tables (`Pass / Oracle Accepted`, or `—` for refusal-only rows).*

Native Dart AOT benchmarks on Apple M4 (`arm64`, macOS 15.6, Dart `3.13.5`) pass every target budget with comfortable headroom—see [`doc/BENCHMARKS.md`](doc/BENCHMARKS.md) for all 13 workloads, memory telemetry, and charts. They were measured with `tex_math` 0.1.0 on its corpus of 352 cases:

| Benchmark | Mean | Median (p50) | p95 | Target |
| :--- | ---: | ---: | ---: | :--- |
| `math_font_from_bytes` | 302.78 us | 299.83 us | 361.10 us | Once per font |
| `cold_font_glyph_decode` | 438.38 us | 439.63 us | 507.40 us | Cold font + decode |
| `inline_expression_layout` | 4.09 us | 4.12 us | 4.45 us | `< 50 us` |
| `notebook_50_equations` | 474.49 us | 439.41 us | 1.126 ms | `< 5 ms` |
| `cached_display_list_lookup` | 0.13 us | 0.13 us | 0.16 us | Paint-only cost |
| `lru_cache_mixed_eviction` | 62.82 us | 62.49 us | 71.11 us | Bounded 32-entry LRU |
| `corpus_full_dispatch` (352 cases) | 4.269 ms | 4.241 ms | 4.620 ms | Full corpus pass |
| `display_list_to_svg_small` / `large` | 75.02 us / 428.90 us | 72.82 us / 422.19 us | 81.23 us / 458.93 us | Real CFF SVG |

## Documentation

| Guide | Description |
| :--- | :--- |
| **[Architecture & Design](doc/ARCHITECTURE.md)** | Five-stage TeX pipeline, OpenType math table usage, oracle divergences, accessibility, and safety budgets. |
| **[API Manual](doc/API_MANUAL.md)** | Complete public API reference across `tex_math` ([pub.dev API docs](https://pub.dev/documentation/tex_math/latest/)) and `tex_math_flutter` ([pub.dev API docs](https://pub.dev/documentation/tex_math_flutter/latest/)). |
| **[Studio Guide](doc/STUDIO_GUIDE.md)** | Comparison Studio workflows, pixel and curtain diffing, keyboard navigation, and headless tests. |
| **[Reference Pins](REFERENCE.md)** | Pinned MathJax `4.1.3`, JupyterLab, font versions, and package tiers. |
| **[Coverage Matrix](doc/COVERAGE.md)** | Full corpus parity breakdown across packages, features, and error classes. |
| **[Benchmarks](doc/BENCHMARKS.md)** | Native Dart AOT measurements, RSS memory telemetry, and regression gates. |
| **[Reference Sync](doc/REFERENCE_SYNC.md)** | Procedure for verifying and updating upstream reference pins. |
| **[Releasing](doc/RELEASING.md)** | Lockstep versioning checks, release tagging, and pub.dev publishing order. |
| **[Security Policy](SECURITY.md)** | Input budgets, font hardening, safe serialization, Studio isolation, and vulnerability reporting. |

## License

* **`tex_math` & `tex_math_flutter`**: Copyright (c) 2026 Tony Kinnis — [MIT License](LICENSE).
* **Bundled Math Font (`NewCMMath-Regular.otf` `8.1.1`)**: New Computer Modern Math — [GUST Font License 1.0](packages/tex_math_flutter/assets/fonts/GUST-FONT-LICENSE.txt).
