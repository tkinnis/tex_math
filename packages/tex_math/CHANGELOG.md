## 0.2.0

Many formulas that 0.1.0 drew wrongly or refused are drawn as MathJax `4.1.3` draws them, and text in scripts such as Chinese has its own room in the layout.

### Breaking Changes

- The sealed `DisplayItem` has a new case, `TextItem`, for text that the math font has no glyphs for, such as Chinese. Add `case TextItem():` to each `switch` over display items, and draw `item.run.text` there at the size `item.sizeEm`, no wider than `item.widthEm`, in a font that has the characters. `item.run.isBold` and `item.run.isItalic` give its weight and slant.
- `TexMathFontVariant` has two new cases, `roundhand` and `boldRoundhand`, for the letters of `\mathscr` and `\mathbfscr`. Add them to each exhaustive `switch`. If you have one design for both kinds of script letter, treat them like `script` and `boldScript`.
- `\limits` and `\nolimits` after something that is not an operator are refused with `TexMathSyntaxError`. Instead of `\mathrm{max}\limits_x`, write `\operatorname*{max}_x` or `\mathop{\mathrm{max}}\limits_x`.
- `\limits` directly after `\operatorname{...}` has no effect, as in MathJax: `\operatorname{max}\limits_x` is accepted and puts the x at the side, where 0.1.0 put it below. Write `\operatorname*{max}_x`.
- The length of a row has to follow `\\` directly, as in MathJax. Write `\\[24pt]`: after a space, as in `\\ [24pt]`, the bracket is drawn as part of the next row. The star of `\\*` has to follow directly too.
- The content of `\colorbox`, `\fcolorbox`, and `\fbox` is text, as in LaTeX. Put mathematics in dollars: write `\colorbox{yellow}{$x^2$}`, since `\colorbox{yellow}{x^2}` is refused and the letter in `\fbox{x}` is upright. The content of `\boxed` is mathematics, as before.
- Some malformed formulas that 0.1.0 accepted are refused: an unknown command in an operator name (`\operatorname{\foo}`) or in a unit (`\pu{\foo}`), a `$` in an operator name (`\operatorname{$x$}`), a row spacing in a unit that MathJax does not read (`a \\[6sp] b`), a second `\over` after a font switch (`a \over \rm b \over c`), an unknown bond (`\ce{A\bond{?}B}`), and a `$` without its partner in `\ce`.
- The syntax tree describes some formulas differently. `OperatorNode.operatorName` is the plain text of the name, or empty when plain text cannot express it, and `OperatorNode.body` holds the parsed name. `MatrixNode.columnLines` can hold `dashed`, or the spelling of a mixed group of lines such as `|:`. Dots such as `\ldots` have the atom class `inner`.
- The size of many formulas changes, because the fixes below change their spacing or their rows. If you compare rendered formulas with stored images, check those images and record them again.

### New Features

- Text that the math font has no glyphs for gets room of its own in the layout, inside `\text` and outside it: `\text{损失函数} = -\sum_i y_i \log p_i`. Pass `measureText` to `TexMathEngine.layout`, `render`, or `renderToSvg` to supply its real width; otherwise the width is estimated. SVG writes the text as `<text>` in the viewer's serif font, fitted to that width. ([#5](https://github.com/tkinnis/tex_math/issues/5))
- `\rule`, `\raise`, `\lower`, `\vcenter`, `\strut`, and `\mathstrut` are supported: `a \rule{2em}{0.5ex} b`. ([#10](https://github.com/tkinnis/tex_math/issues/10))
- `MathFont.variationGlyph` returns the glyph that a font has for a character followed by a variation selector.

### Fixes

**Operators and limits**

- Commands inside `\operatorname`, `\operatorname*`, and `\DeclareMathOperator` are typeset instead of drawn as their source: `\operatorname{arg\,min}`, `\operatorname{\mathbf{Cov}}`. ([#4](https://github.com/tkinnis/tex_math/issues/4))
- `\mathop{...}\limits`, `\underset`, `\overset`, and `\stackrel` place their labels above and below in every style: `\underset{x}{\operatorname{argmin}}`. `movableLimits` on `OperatorNode` and `ScriptNode` tells whether limits may move to the side. ([#4](https://github.com/tkinnis/tex_math/issues/4))

**Rows and tables**

- `\\` outside an environment starts a new row: `a = b \\ c = d`. `SpaceNode.isLineBreak` marks the break. ([#6](https://github.com/tkinnis/tex_math/issues/6))
- `\\[length]` sets the gap between two rows. Inside an environment the length is added to the usual gap: `\begin{aligned} a &= b \\[24pt] c &= d \end{aligned}`. `MatrixNode.rowSpacings` and `SpaceNode.lineSpacingEm` hold the length. ([#6](https://github.com/tkinnis/tex_math/issues/6))
- `:` in a column specification and `\hdashline` draw dashed lines: `\begin{array}{c:c} a & b \\ \hdashline c & d \end{array}`. Three or more column lines in a row are all drawn. ([#7](https://github.com/tkinnis/tex_math/issues/7))

**Boxes and packages**

- `\colorbox`, `\fcolorbox`, and `\fbox` accept mathematics in dollars: `\colorbox{yellow}{$z$}`. A `\colorbox` that is alone in a table cell keeps its own size. ([#9](https://github.com/tkinnis/tex_math/issues/9))
- `\require{AMScd}` loads the commutative diagram package, as `\require{amscd}` does. ([#9](https://github.com/tkinnis/tex_math/issues/9))
- The arrows of a `CD` diagram are at least 2.75 em long and 1.75 em tall, and its rows and columns have the gaps that MathJax gives them.
- `\mbox` and `\hbox` keep the size of the text around the formula, also in a script: `x_{\mbox{max}}`. `\text` takes the size of the script, as before.

**Chemistry and units**

- The label of a reaction arrow is typeset as chemistry: `\ce{A ->[H2O] B}` lowers the 2, and `\ce{A ->[H+] B}` raises the charge. `->T[...]` reads a label as text and `->C[...]` as chemistry. ([#8](https://github.com/tkinnis/tex_math/issues/8))
- `*` draws the dot of a hydrate: `\ce{KCr(SO4)2*12H2O}`. ([#8](https://github.com/tkinnis/tex_math/issues/8))
- `\pu` raises powers (`\pu{1.2e3 kJ mol-1}`), sets `//` as a fraction (`\pu{kJ//mol}`), and groups the digits of long numbers by three. ([#8](https://github.com/tkinnis/tex_math/issues/8))
- `<=>>`, `<<=>`, and `<-->` draw arrows of their own, and `<=>` is as long as `->`.
- A letter in a script is slanted only when the whole script is a formula: `\ce{A_{n+1}}` slants the n, and `\ce{A^{n/2}}` does not. A subscript that is a fraction, as in `\ce{A_{1/2}}`, is drawn as one. The numbers before a nuclide line up on the right.

**Letters and spacing**

- The scripts of single characters stand on one line, whatever the height and depth of the character: `x_i + y_i`, `a^2 + b^2`. A letter with an accent, a colour, or a link counts as a character.
- `\dots` stands on the axis before an operator and on the baseline elsewhere: `x_1 + \dots + x_n`. ([#11](https://github.com/tkinnis/tex_math/issues/11))
- `\mathscr{L}` and `\mathcal{L}` draw different letters. ([#11](https://github.com/tkinnis/tex_math/issues/11))
- A typed `:` is spaced as a relation, as in `\{x : x > 0\}`. `\colon` stays punctuation.
- `\bigm` and its larger forms are spaced as relations, and `\big` and its larger forms as ordinary symbols: `P(A \bigm| B)`. `DelimiterNode.atomClass` holds the class.
- Operators typed as Unicode characters, such as `≤`, `→`, `±`, and `∑`, are spaced like their commands.
- `~` and `\ ` are as wide as the space of the font.
- `\over`, `\choose`, and the other infix fractions take the whole group when a font, size, style, or colour switch stands in it: `a \rm b \over c` puts both letters over the bar.

**MathML and spoken text**

- MathML writes the numbers before a nuclide as `mmultiscripts`, writes `\mathchoice` once, and gives `\vphantom`, `\hphantom`, `\smash`, `\llap`, `\rlap`, and `\clap` the size they are laid out with.
- Spoken text says one style of a `\mathchoice` and skips scripts that hold only placeholders.

### Documentation

- The READMEs and the API manual link to pub.dev and show the install commands.

## 0.1.0

- Initial release of the pure-Dart five-stage TeX math engine (`TexMathEngine`), OpenType `MATH`/CFF/CFF2/`glyf` parser (`MathFont`), Appendix G layout engine, immutable AST and display-list models, SVG/MathML/spoken-text exporters, and safety budgets (`TexMathBudgets`).
- Configurable equation numbering via `TexMathTagMode` (`none`, `ams`, `all`), `TagNode.targetId` cross-reference targeting, and `TexMathOptions.multlineWidthEm`, `multline` / `multlined`, `\shoveleft`, and `\shoveright` layout support.
- Non-layout `AnchorItem` hitbox bounds (`widthEm`, `heightEm`, `depthEm`) and safe `href` handling (`AnchorItem.href`), SVG `<a>` link overlays, and `TexMathColorRole.accent` styling for `\href`, `\ref`, and `\eqref`.
- Structured `TexMathError` hierarchy with UTF-16 source spans, 1-based positions, and `formattedMessage` / `formatWithSource` diagnostics.
- Verified across 352 corpus expressions (315 rendered across 42 TeX/MathJax packages, 37 malformed inputs refused) against MathJax `4.1.3`.
