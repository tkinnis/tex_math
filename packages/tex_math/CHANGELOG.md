## Unreleased

- Commands inside `\operatorname`, `\operatorname*`, and `\DeclareMathOperator` are typeset instead of drawn as their source, so `\operatorname{arg\,min}` and `\operatorname{\mathbf{Cov}}` read as intended. `OperatorNode.body` holds the parsed name.
- `\mathop{...}\limits`, `\underset`, `\overset`, and `\stackrel` place their labels above and below in inline style too, and `\limits` after anything that is not an operator is refused with `TexMathSyntaxError`. `OperatorNode.movableLimits` and `ScriptNode.movableLimits` record which limits may move beside their base.
- `\\` outside an alignment environment starts a new row, with `\\[length]` setting the space between the two rows. `SpaceNode.isLineBreak` and `SpaceNode.lineSpacingEm` describe the break.
- `\over`, `\choose`, and the other infix fractions take the whole group when a font, size, style, or colour switch stands in it, so `a \rm b \over c` puts both letters over the bar. A size, style, or colour switch ends at the fraction command, and a font switch goes on after it. A second `\over` after a switch is refused with `TexMathSyntaxError`.
- `\\[length]` widens or narrows the gap between two rows of a matrix, array, alignment, `cases`, `\substack`, or `CD` diagram. `MatrixNode.rowSpacings` holds the lengths.
- Text that the math font has no glyphs for, such as Chinese inside or outside `\text`, is laid out as a `TextItem` with room of its own instead of as missing glyphs. `measureText` on `TexMathEngine.layout`, `render`, and `renderToSvg` supplies its width, which is otherwise estimated as MathJax does without a browser. SVG writes it as `<text>` in the viewer's serif font, fitted to that width. A `switch` over the sealed `DisplayItem` needs a case for `TextItem`.
- `:` in a column specification draws a dashed line, `\hdashline` draws dashes instead of a solid line, and three or more column lines in a row are all drawn. Of a `\hline` and a `\hdashline` at the same place the last one is drawn.
- `\mbox` and `\hbox` set their content in text style wherever they stand, so `x_{\mbox{max}}` draws full-size letters. `\text` takes the size of the script, as before.
- `\colorbox`, `\fcolorbox`, and `\fbox` take text, in which `$...$` sets mathematics, as in LaTeX and MathJax. Letters outside the dollars are upright, and `\colorbox{yellow}{x^2}` is refused with `TexMathSyntaxError`. A `\colorbox` that is alone in a table cell keeps its own size.
- Added `\rule`, `\raise`, `\lower`, `\vcenter`, `\strut`, and `\mathstrut`.
- `\ce` typesets the labels of a reaction arrow as chemistry, so `\ce{A ->[H2O] B}` lowers the 2 and charges in a label are raised. `->T[...]` and `->C[...]` read a label as text or as chemistry, `<=>>`, `<<=>`, and `<-->` draw arrows of their own, `*` and ` . ` draw the dot of a hydrate, and nuclide numbers line up on the right. `<=>` and `<-->` without a label are as long as `->`. A letter in a script is a variable only when the script is a formula as a whole, so `\ce{A_{n+1}}` slants the n and `\ce{A^{n/2}}` does not. A subscript that is a fraction, as in `\ce{A_{1/2}}`, is drawn as one, and a slash in a superscript stands on the line. An unknown `\bond` type and an unclosed `$` are refused with `TexMathSyntaxError`.
- `\pu` raises the powers of numbers and units (`\pu{1.2e3 kJ mol-1}`), sets `//` as a fraction, keeps `/` on the line, and groups the digits of long numbers by three.
- MathML export writes the numbers before a nuclide as `mmultiscripts` with `mprescripts`.
- MathML export writes `\mathchoice` once, and gives `\vphantom`, `\hphantom`, `\smash`, `\llap`, `\rlap`, and `\clap` the size they are laid out with. Spoken text says one style of a `\mathchoice` and skips scripts that hold only placeholders.
- `\dots` sits on the axis before a relation or a binary operator and on the baseline elsewhere, and all dots but `\vdots` have the thin space of an inner atom around them.
- A typed `:` is spaced as a relation, so `\{x : x > 0\}` and `a := b` read as in LaTeX. `\colon` stays punctuation.
- `\bigm`, `\Bigm`, `\biggm`, and `\Biggm` are spaced as relations, and `\big` and its larger forms as ordinary symbols. `DelimiterNode.atomClass` holds the class.
- Relations, arrows, binary operators, and large operators typed as Unicode characters, such as `≤`, `→`, `±`, and `∑`, are spaced as such.
- `\mathscr` and `\mathbfscr` draw the roundhand capitals of the font, apart from the calligraphic ones of `\mathcal`. `MathFont.variationGlyph` reads the glyph of a variation sequence, and a `switch` over `TexMathFontVariant` needs cases for `roundhand` and `boldRoundhand`.
- `~` and `\ ` are as wide as the space of the font.
- `\require{AMScd}` loads the commutative diagram package, as `\require{amscd}` does.

## 0.1.1

- Added live pub.dev version badges, `dart pub add` install commands, and pub.dev package and API reference links across the repository README, package README, and API manual.

## 0.1.0

- Initial release of the pure-Dart five-stage TeX math engine (`TexMathEngine`), OpenType `MATH`/CFF/CFF2/`glyf` parser (`MathFont`), Appendix G layout engine, immutable AST and display-list models, SVG/MathML/spoken-text exporters, and safety budgets (`TexMathBudgets`).
- Configurable equation numbering via `TexMathTagMode` (`none`, `ams`, `all`), `TagNode.targetId` cross-reference targeting, and `TexMathOptions.multlineWidthEm`, `multline` / `multlined`, `\shoveleft`, and `\shoveright` layout support.
- Non-layout `AnchorItem` hitbox bounds (`widthEm`, `heightEm`, `depthEm`) and safe `href` handling (`AnchorItem.href`), SVG `<a>` link overlays, and `TexMathColorRole.accent` styling for `\href`, `\ref`, and `\eqref`.
- Structured `TexMathError` hierarchy with UTF-16 source spans, 1-based positions, and `formattedMessage` / `formatWithSource` diagnostics.
- Verified across 352 corpus expressions (315 rendered across 42 TeX/MathJax packages, 37 malformed inputs refused) against MathJax `4.1.3`.
