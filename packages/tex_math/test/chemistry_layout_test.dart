import 'dart:io';

import 'package:test/test.dart';
import 'package:tex_math/src/parser/mhchem_parser.dart';
import 'package:tex_math/tex_math.dart';

/// Agreement with the pinned MathJax oracle, in ems.
///
/// Heights of scripts follow the font's MATH constants, so the scripts below
/// carry the positions those constants give.
const double _toleranceEm = 0.02;

const double _script = 0.7;
const double _scriptScript = 0.5;

typedef _Placed = (String glyph, double xEm, double yEm, double scale);
typedef _Rect = (double xEm, double yEm, double widthEm);

void main() {
  late TexMathEngine engine;

  setUpAll(() {
    engine = TexMathEngine(
      font: MathFont.fromBytes(_locateBundledFont().readAsBytesSync()),
    );
  });

  List<GlyphItem> glyphsOf(String tex) =>
      engine.render(tex).displayList.items.whereType<GlyphItem>().toList();

  String drawnText(String tex) =>
      String.fromCharCodes(glyphsOf(tex).map((GlyphItem g) => g.codePoint));

  /// The pieces of the stretched arrow in [tex], which stand for no character.
  List<GlyphItem> arrowPiecesOf(String tex) =>
      glyphsOf(tex).where((GlyphItem g) => g.codePoint == 0).toList();

  /// Expects the glyphs of [tex] that stand for a character, and pieces of a
  /// stretched arrow beside them only when [hasStretchedArrow].
  void expectDrawn(
    String tex,
    List<_Placed> expected, {
    List<_Rect> rules = const <_Rect>[],
    bool hasStretchedArrow = false,
  }) {
    expect(
      arrowPiecesOf(tex),
      hasStretchedArrow ? isNotEmpty : isEmpty,
      reason: 'pieces of an arrow in $tex',
    );
    final List<GlyphItem> glyphs = glyphsOf(
      tex,
    ).where((GlyphItem g) => g.codePoint != 0).toList();
    expect(
      glyphs.map((GlyphItem g) => String.fromCharCode(g.codePoint)).toList(),
      expected.map((_Placed p) => p.$1).toList(),
      reason: 'glyphs of $tex',
    );
    for (int i = 0; i < expected.length; i++) {
      final (String glyph, double x, double y, double scale) = expected[i];
      final String at = '$glyph at $i in $tex';
      expect(glyphs[i].glyphId, isNot(0), reason: 'no glyph for $at');
      expect(glyphs[i].xEm, closeTo(x, _toleranceEm), reason: 'x of $at');
      expect(glyphs[i].yEm, closeTo(y, _toleranceEm), reason: 'y of $at');
      expect(
        glyphs[i].scaleX,
        closeTo(scale, _toleranceEm),
        reason: 'size of $at',
      );
    }
    final List<RuleItem> drawn = engine
        .render(tex)
        .displayList
        .items
        .whereType<RuleItem>()
        .toList();
    expect(drawn, hasLength(rules.length), reason: 'rules of $tex');
    for (int i = 0; i < rules.length; i++) {
      final (double x, double y, double width) = rules[i];
      expect(drawn[i].xEm, closeTo(x, _toleranceEm), reason: '$tex: rule x');
      expect(drawn[i].yEm, closeTo(y, _toleranceEm), reason: '$tex: rule y');
      expect(
        drawn[i].widthEm,
        closeTo(width, _toleranceEm),
        reason: '$tex: rule width',
      );
    }
  }

  group('Physical units', () {
    test('raise the power of ten and the powers of the units', () {
      expectDrawn(r'\pu{1.2e3 kJ mol-1}', const <_Placed>[
        ('1', 0.00, 0.00, 1.0),
        ('.', 0.50, 0.00, 1.0),
        ('2', 0.78, 0.00, 1.0),
        ('⋅', 1.50, 0.00, 1.0),
        ('1', 2.00, 0.00, 1.0),
        ('0', 2.50, 0.00, 1.0),
        ('3', 3.00, 0.42, _script),
        ('k', 3.74, 0.00, 1.0),
        ('J', 4.26, 0.00, 1.0),
        ('m', 4.95, 0.00, 1.0),
        ('o', 5.78, 0.00, 1.0),
        ('l', 6.28, 0.00, 1.0),
        ('−', 6.56, 0.44, _script),
        ('1', 7.11, 0.44, _script),
      ]);
    });

    test('set a double slash as a fraction in text style', () {
      expectDrawn(
        r'\pu{kJ//mol}',
        const <_Placed>[
          ('k', 0.42, 0.39, _script),
          ('J', 0.79, 0.39, _script),
          ('m', 0.22, -0.34, _script),
          ('o', 0.80, -0.34, _script),
          ('l', 1.15, -0.34, _script),
        ],
        rules: const <_Rect>[(0.12, 0.23, 1.33)],
      );
    });

    test('keep a single slash on the line, with its parenthesis', () {
      expectDrawn(r'\pu{J/(mol K)}', const <_Placed>[
        ('J', 0.00, 0.00, 1.0),
        ('/', 0.68, 0.00, 1.0),
        ('(', 1.35, 0.00, 1.0),
        ('m', 1.74, 0.00, 1.0),
        ('o', 2.57, 0.00, 1.0),
        ('l', 3.07, 0.00, 1.0),
        ('K', 3.51, 0.00, 1.0),
        (')', 4.29, 0.00, 1.0),
      ]);
    });

    test('group the digits of a long number by three', () {
      expectDrawn(r'\pu{12345.67890 m}', const <_Placed>[
        ('1', 0.00, 0.00, 1.0),
        ('2', 0.50, 0.00, 1.0),
        ('3', 1.11, 0.00, 1.0),
        ('4', 1.61, 0.00, 1.0),
        ('5', 2.11, 0.00, 1.0),
        ('.', 2.61, 0.00, 1.0),
        ('6', 2.89, 0.00, 1.0),
        ('7', 3.39, 0.00, 1.0),
        ('8', 3.89, 0.00, 1.0),
        ('9', 4.50, 0.00, 1.0),
        ('0', 5.00, 0.00, 1.0),
        ('m', 5.83, 0.00, 1.0),
      ]);
    });

    test('raise the ring of a degree', () {
      expectDrawn(r'\pu{25 °C}', const <_Placed>[
        ('2', 0.00, 0.00, 1.0),
        ('5', 0.50, 0.00, 1.0),
        ('∘', 1.33, 0.36, _script),
        ('C', 1.67, 0.00, 1.0),
      ]);
    });
  });

  group('Chemical formulas', () {
    test('lower a count and raise the charge after it', () {
      expectDrawn(r'\ce{SO4^2-}', const <_Placed>[
        ('S', 0.00, 0.00, 1.0),
        ('O', 0.56, 0.00, 1.0),
        ('4', 1.33, -0.25, _script),
        ('2', 1.74, 0.47, _script),
        ('−', 2.09, 0.47, _script),
      ]);
    });

    test('align the mass and atomic numbers of a nuclide on the right', () {
      expectDrawn(r'\ce{^{227}_{90}Th+}', const <_Placed>[
        ('2', -0.03, 0.47, _script),
        ('2', 0.32, 0.47, _script),
        ('7', 0.67, 0.47, _script),
        ('9', 0.32, -0.25, _script),
        ('0', 0.67, -0.25, _script),
        ('T', 1.08, 0.00, 1.0),
        ('h', 1.80, 0.00, 1.0),
        ('+', 2.36, 0.47, _script),
      ]);
    });

    test('draw the dot of a hydrate on the axis, for a star and a point', () {
      for (final String tex in <String>[
        r'\ce{CuSO4*5H2O}',
        r'\ce{CuSO4 . 5H2O}',
      ]) {
        expectDrawn(tex, const <_Placed>[
          ('C', 0.00, 0.00, 1.0),
          ('u', 0.72, 0.00, 1.0),
          ('S', 1.28, 0.00, 1.0),
          ('O', 1.83, 0.00, 1.0),
          ('4', 2.61, -0.25, _script),
          ('⋅', 3.18, 0.00, 1.0),
          ('5', 3.63, 0.00, 1.0),
          ('H', 4.30, 0.00, 1.0),
          ('2', 5.05, -0.25, _script),
          ('O', 5.45, 0.00, 1.0),
        ]);
      }
    });

    test('set an amount written with a slash as a small fraction', () {
      expectDrawn(
        r'\ce{1/2H2O}',
        const <_Placed>[
          ('1', 0.22, 0.39, _script),
          ('2', 0.22, -0.34, _script),
          ('H', 0.96, 0.00, 1.0),
          ('2', 1.71, -0.25, _script),
          ('O', 2.11, 0.00, 1.0),
        ],
        rules: const <_Rect>[(0.12, 0.23, 0.55)],
      );
    });

    test('set a subscript that is a fraction as one', () {
      expectDrawn(
        r'\ce{A_{12/34}}',
        const <_Placed>[
          ('A', 0.00, 0.00, 1.0),
          ('1', 0.90, 0.03, _scriptScript),
          ('2', 1.15, 0.03, _scriptScript),
          ('3', 0.90, -0.49, _scriptScript),
          ('4', 1.15, -0.49, _scriptScript),
        ],
        rules: const <_Rect>[(0.83, -0.09, 0.64)],
      );
      expect(drawnText(r'\ce{A_{-n/2}}'), 'A−𝑛2');
      expect(drawnText(r'\ce{A_{$n$/2$m$}}'), 'A𝑛2𝑚');
    });

    test('keep a slash in a superscript, and beside more in a subscript', () {
      expectDrawn(r'\ce{A^{1/2}}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('1', 0.75, 0.47, _script),
        ('/', 1.10, 0.47, _script),
        ('2', 1.45, 0.47, _script),
      ]);
      expectDrawn(r'\ce{A_{1/2,3}}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('1', 0.75, -0.25, _script),
        ('/', 1.10, -0.25, _script),
        ('2', 1.45, -0.25, _script),
        (',', 1.80, -0.25, _script),
        ('3', 1.99, -0.25, _script),
      ]);
    });

    test('read a letter as a variable only in a script that is a formula', () {
      const Map<String, String> drawn = <String, String>{
        // Letters, each apart from the next by digits, signs and commas.
        r'\ce{A^n}': 'A\u{1D45B}',
        r'\ce{A_{2n+1}}': 'A2\u{1D45B}+1',
        r'\ce{A^{n+1}}': 'A\u{1D45B}+1',
        r'\ce{A_{(n-1)}}': 'A(\u{1D45B}\u22121)',
        r'\ce{A_{n,m}}': 'A\u{1D45B},\u{1D45A}',
        r'\ce{A_{i+1}}': 'A\u{1D456}+1',
        r'\ce{A^{2x}}': 'A2\u{1D465}',
        r'\ce{A_{Fe,n}}': 'AFe,\u{1D45B}',
        // Any other sign in the script makes its letters upright names.
        r'\ce{A^{n/2}}': 'An/2',
        r'\ce{A_{1/n}}': 'A1/n',
        r'\ce{A_{n1/2}}': 'An1/2',
        r'\ce{A^{(n)}}': 'A(n)',
        r'\ce{A^{n=1}}': 'An=1',
        r'\ce{A_{n=1}}': 'An=1',
        r'\ce{A^{Fe,n}}': 'AFe,n',
        r'\ce{A_i}': 'Ai',
        // A state of aggregation keeps its letters upright after a variable.
        r'\ce{A_{n(m)}}': 'A\u{1D45B}(m)',
        // The multiplication sign of a neutral charge.
        r'\ce{A^x}': 'A\u00D7',
        r'\ce{A^{xy}}': 'A\u00D7y',
        // Dollars and a fraction hold variables whatever is around them.
        r'\ce{A^{$n$/2}}': 'A\u{1D45B}/2',
        r'\ce{A_{n/2}}': 'A\u{1D45B}2',
      };
      for (final MapEntry<String, String> entry in drawn.entries) {
        expect(drawnText(entry.key), entry.value, reason: entry.key);
      }
    });

    test('keep a decimal number in a script together', () {
      expectDrawn(r'\ce{A^{12.34}}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('1', 0.75, 0.47, _script),
        ('2', 1.10, 0.47, _script),
        ('.', 1.45, 0.47, _script),
        ('3', 1.64, 0.47, _script),
        ('4', 1.99, 0.47, _script),
      ]);
      expectDrawn(r'\ce{A_{12,5}}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('1', 0.75, -0.25, _script),
        ('2', 1.10, -0.25, _script),
        (',', 1.45, -0.25, _script),
        ('5', 1.64, -0.25, _script),
      ]);
    });

    test('draw a bond without the space of a minus sign', () {
      expectDrawn(r'\ce{A-B}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('−', 0.75, 0.00, 1.0),
        ('B', 1.53, 0.00, 1.0),
      ]);
      expectDrawn(r'\ce{A\bond{~-}C}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('−', 0.75, -0.10, 1.0),
        ('┄', 0.75, 0.10, 1.0),
        ('C', 1.42, 0.00, 1.0),
      ]);
    });

    test('draw each bond with its own lines', () {
      const Map<String, List<(String, double, double)>> bonds =
          <String, List<(String, double, double)>>{
            r'-': <(String, double, double)>[('−', 0.75, 0.0)],
            r'=': <(String, double, double)>[('=', 0.75, 0.0)],
            r'#': <(String, double, double)>[('≡', 0.75, 0.0)],
            r'\bond{-}': <(String, double, double)>[('−', 0.75, 0.0)],
            r'\bond{1}': <(String, double, double)>[('−', 0.75, 0.0)],
            r'\bond{=}': <(String, double, double)>[('=', 0.75, 0.0)],
            r'\bond{2}': <(String, double, double)>[('=', 0.75, 0.0)],
            r'\bond{#}': <(String, double, double)>[('≡', 0.75, 0.0)],
            r'\bond{3}': <(String, double, double)>[('≡', 0.75, 0.0)],
            r'\bond{~}': <(String, double, double)>[('┄', 0.75, 0.0)],
            r'\bond{~-}': <(String, double, double)>[
              ('−', 0.75, -0.1),
              ('┄', 0.75, 0.1),
            ],
            r'\bond{~--}': <(String, double, double)>[
              ('−', 0.75, -0.2),
              ('┄', 0.75, 0.2),
              ('−', 0.75, 0.0),
            ],
            r'\bond{~=}': <(String, double, double)>[
              ('−', 0.75, -0.2),
              ('┄', 0.75, 0.2),
              ('−', 0.75, 0.0),
            ],
            r'\bond{-~-}': <(String, double, double)>[
              ('−', 0.75, -0.2),
              ('−', 0.75, 0.2),
              ('┄', 1.03, 0.0),
            ],
            r'\bond{...}': <(String, double, double)>[
              ('⋅', 0.75, 0.0),
              ('⋅', 1.03, 0.0),
              ('⋅', 1.31, 0.0),
            ],
            r'\bond{....}': <(String, double, double)>[
              ('⋅', 0.75, 0.0),
              ('⋅', 1.03, 0.0),
              ('⋅', 1.31, 0.0),
              ('⋅', 1.58, 0.0),
            ],
            r'\bond{->}': <(String, double, double)>[('→', 0.75, 0.0)],
            r'\bond{<-}': <(String, double, double)>[('←', 0.75, 0.0)],
            r'\bond{<}': <(String, double, double)>[('<', 0.75, 0.0)],
            r'\bond{>}': <(String, double, double)>[('>', 0.75, 0.0)],
          };
      const Map<String, double> ends = <String, double>{
        r'\bond{~}': 1.42,
        r'\bond{~-}': 1.42,
        r'\bond{-~-}': 1.69,
        r'\bond{...}': 1.58,
        r'\bond{....}': 1.86,
        r'\bond{->}': 1.75,
        r'\bond{<-}': 1.75,
      };
      bonds.forEach((String bond, List<(String, double, double)> lines) {
        expectDrawn('\\ce{A${bond}B}', <_Placed>[
          ('A', 0.00, 0.00, 1.0),
          for (final (String glyph, double x, double y) in lines)
            (glyph, x, y, 1.0),
          ('B', ends[bond] ?? 1.53, 0.00, 1.0),
        ]);
      });
    });

    test('draw a gas with an arrow up and a precipitate with one down', () {
      const Map<String, String> marks = <String, String>{
        'v': '↓',
        '(v)': '↓',
        '^': '↑',
        '(^)': '↑',
      };
      marks.forEach((String mark, String arrow) {
        expectDrawn('\\ce{A $mark}', <_Placed>[
          ('A', 0.00, 0.00, 1.0),
          (arrow, 1.03, 0.00, 1.0),
        ]);
      });
      expectDrawn(r'\ce{A v + B}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('↓', 1.03, 0.00, 1.0),
        ('+', 2.03, 0.00, 1.0),
        ('B', 3.03, 0.00, 1.0),
      ]);
    });

    test('set a state of aggregation upright after a small space', () {
      expectDrawn(r'\ce{N2(g)}', const <_Placed>[
        ('N', 0.00, 0.00, 1.0),
        ('2', 0.75, -0.25, _script),
        ('(', 1.27, 0.00, 1.0),
        ('g', 1.66, 0.00, 1.0),
        (')', 2.16, 0.00, 1.0),
      ]);
      expectDrawn(r'\ce{N2 (aq)}', const <_Placed>[
        ('N', 0.00, 0.00, 1.0),
        ('2', 0.75, -0.25, _script),
        ('(', 1.27, 0.00, 1.0),
        ('a', 1.66, 0.00, 1.0),
        ('q', 2.16, 0.00, 1.0),
        (')', 2.68, 0.00, 1.0),
      ]);
    });

    test('raise the dot of a radical and an oxidation state', () {
      expectDrawn(r'\ce{OCO^{.-}}', const <_Placed>[
        ('O', 0.00, 0.00, 1.0),
        ('C', 0.78, 0.00, 1.0),
        ('O', 1.50, 0.00, 1.0),
        ('∙', 2.32, 0.47, _script),
        ('−', 2.71, 0.47, _script),
      ]);
      expectDrawn(r'\ce{Fe^{II}2}', const <_Placed>[
        ('F', 0.00, 0.00, 1.0),
        ('e', 0.65, 0.00, 1.0),
        ('I', 1.10, 0.47, _script),
        ('I', 1.35, 0.47, _script),
        ('2', 1.66, -0.25, _script),
      ]);
    });

    test('point at the formula that is refused', () {
      for (final String tex in <String>[
        r'x + \ce{A\bond{?}B}',
        r'x + \ce{A $b}',
        r'x + \pu{2 $b}',
        'x + \\ce{${'{' * 70}A${'}' * 70}}',
        'x + \\pu{${'{' * 70}m${'}' * 70}}',
      ]) {
        expect(
          () => engine.render(tex),
          throwsA(
            isA<TexMathError>().having(
              (TexMathError e) => e.span,
              'span',
              const SourceSpan(4, 7),
            ),
          ),
          reason: tex,
        );
      }
    });

    test('read a line break of any kind as a space', () {
      List<(int, double, double)> placed(String tex) => <(int, double, double)>[
        for (final GlyphItem g in glyphsOf(tex)) (g.codePoint, g.xEm, g.yEm),
      ];
      for (final String template in <String>[
        r'\ce{SO4^{2-|}}',
        r'\ce{A^{2|}}',
        r'\ce{A|->[a|b]|B}',
        r'\ce{A (g,|x)}',
        r'\pu{2|kJ|mol-1}',
      ]) {
        final List<(int, double, double)> expected = placed(
          template.replaceAll('|', ' '),
        );
        for (final String lineBreak in <String>[
          '\n',
          '\r\n',
          '\r',
          '\u2028',
          '\u2029',
        ]) {
          expect(
            placed(template.replaceAll('|', lineBreak)),
            expected,
            reason: '$template with ${lineBreak.codeUnits}',
          );
        }
      }
    });
  });

  group('Reaction arrows', () {
    test('typeset the label as chemistry', () {
      expectDrawn(r'\ce{A ->[H2O] B}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('H', 1.30, 0.88, _script),
        ('2', 1.83, 0.71, _scriptScript),
        ('O', 2.12, 0.88, _script),
        ('B', 3.21, 0.00, 1.0),
      ], hasStretchedArrow: true);
    });

    test('raise the charges in the labels above and below', () {
      expectDrawn(r'\ce{A ->[Fe^3+][SO4^2-] B}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('F', 1.53, 0.72, _script),
        ('e', 1.99, 0.72, _script),
        ('3', 2.30, 1.04, _scriptScript),
        ('+', 2.55, 1.04, _scriptScript),
        ('S', 1.30, -0.84, _script),
        ('O', 1.69, -0.84, _script),
        ('4', 2.24, -1.01, _scriptScript),
        ('2', 2.53, -0.51, _scriptScript),
        ('−', 2.78, -0.51, _scriptScript),
        ('B', 3.76, 0.00, 1.0),
      ], hasStretchedArrow: true);
    });

    test('read a label marked T as text with mathematics in it', () {
      expectDrawn(r'\ce{A ->T[$x$ y] B}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('𝑥', 1.30, 0.85, _script),
        ('\u00A0', 1.70, 0.85, _script),
        ('y', 1.94, 0.85, _script),
        ('B', 2.86, 0.00, 1.0),
      ], hasStretchedArrow: true);
    });

    test('put the head of a labelled arrow at the end it points to', () {
      final MathFont font = engine.font!;
      for (final (String arrow, String plain) in const <(String, String)>[
        ('->', '→'),
        ('<-', '←'),
      ]) {
        final bool pointsRight = arrow == '->';
        final String tex = '\\ce{A $arrow[abcdefgh] B}';
        final List<GlyphItem> pieces = arrowPiecesOf(tex);
        final GlyphAssembly assembly = font.mathTable!.variants
            .horizontalConstruction(
              font.glyphIdForCodePoint(plain.runes.single),
            )!
            .assembly!;
        final List<int> parts = <int>[
          for (final GlyphAssemblyPart part in assembly.parts) part.glyphId,
        ];
        expect(pieces.first.glyphId, parts.first, reason: arrow);
        expect(pieces.last.glyphId, parts.last, reason: arrow);

        // The head is the end piece that reaches above the shaft.
        double heightOf(GlyphItem piece) =>
            font.metricsForGlyph(piece.glyphId).yMax;
        expect(
          heightOf(pieces.last) > heightOf(pieces.first),
          pointsRight,
          reason: 'head of $arrow',
        );

        final List<GlyphItem> label = glyphsOf(
          tex,
        ).where((GlyphItem g) => g.scaleX < 1 && g.codePoint != 0).toList();
        expect(label, hasLength(8));
        expect(pieces.first.xEm, lessThan(label.first.xEm), reason: arrow);
        expect(pieces.last.xEm, greaterThan(label.last.xEm), reason: arrow);
      }
    });

    test('stretch the arrow to the width of its label', () {
      double widthOf(String tex) =>
          engine.render(tex).displayList.metrics.widthEm;
      final double short = widthOf(r'\ce{A ->[a] B}');
      expect(widthOf(r'\ce{A ->[abcdefgh] B}'), greaterThan(short + 1.5));
      expect(
        widthOf(r'\ce{A <=>[abcdefgh] B}'),
        greaterThan(widthOf(r'\ce{A <=>[a] B}') + 0.5),
      );
    });

    test('draw a pair of arrows as long as a single one', () {
      for (final (String arrow, String glyph, double end)
          in const <(String, String, double)>[
            ('->', '⟶', 2.77),
            ('<=>', '⇌', 2.79),
            ('<-->', '⇆', 2.79),
          ]) {
        expectDrawn('\\ce{A $arrow B}', <_Placed>[
          ('A', 0.00, 0.00, 1.0),
          (glyph, 1.03, 0.00, 1.0),
          ('B', end, 0.00, 1.0),
        ]);
      }
    });

    test('draw each arrow with a glyph of the font', () {
      const Map<String, String> arrows = <String, String>{
        '->': '⟶',
        '<-': '⟵',
        '<->': '⟷',
        '<-->': '⇆',
        '<=>': '⇌',
        '<=>>': '⥂',
        '<<=>': '⥄',
      };
      arrows.forEach((String arrow, String glyph) {
        final List<GlyphItem> glyphs = glyphsOf('\\ce{A $arrow B}');
        expect(glyphs, hasLength(3), reason: arrow);
        expect(String.fromCharCode(glyphs[1].codePoint), glyph);
        expect(glyphs[1].glyphId, isNot(0), reason: arrow);
      });
    });
  });

  group('Large chemical input', () {
    String nestedUnit(int levels) =>
        '\\pu{${'{' * levels}a${'//b}' * levels}//b}';
    String nestedNuclide(int levels) =>
        '${r'\ce{^{' * levels}2${'}A}' * levels}';

    test('grows the translation by the same amount for each level', () {
      int unitLength(int levels) => translateMhchemToTex(
        '${'{' * levels}a${'//b}' * levels}//b',
        isPhysicalUnits: true,
      ).length;
      int nuclideLength(int levels) => translateMhchemToTex(
        '^{${nestedNuclide(levels)}}A',
        isPhysicalUnits: false,
      ).length;
      for (final int Function(int) lengthOf in <int Function(int)>[
        unitLength,
        nuclideLength,
      ]) {
        expect(lengthOf(6) - lengthOf(5), lengthOf(3) - lengthOf(2));
      }
    });

    test('draws a few levels and refuses many', () {
      expect(
        glyphsOf(
          nestedUnit(2),
        ).map((GlyphItem g) => String.fromCharCode(g.codePoint)).join(),
        'abbb',
      );
      expectDrawn(nestedNuclide(2), const <_Placed>[
        ('2', -0.05, 0.84, _scriptScript),
        ('A', 0.24, 0.52, _script),
        ('A', 0.82, 0.00, 1.0),
      ]);
      // As deep as nesting may go, each level still draws one letter.
      expect(glyphsOf(nestedNuclide(20)), hasLength(21));
      for (final int levels in <int>[20, 30, 40, 60]) {
        for (final String tex in <String>[
          nestedUnit(levels),
          if (levels > 20) nestedNuclide(levels),
        ]) {
          expect(
            () => engine.render(tex),
            throwsA(isA<TexMathBudgetError>()),
            reason: tex,
          );
        }
      }
    });

    test('takes time in proportion to its length', () {
      final Map<String, String Function(int)> inputs =
          <String, String Function(int)>{
            'arrows with an open label': (int n) => '->[' * n,
            'commands with an open bracket': (int n) => r'\a[' * n,
            'commands with one closing bracket': (int n) => '${r'\a[' * n}]',
            'primes': (int n) => 'A${"'" * n}',
            'crosses in a script': (int n) => 'A^{${'x1' * n}}',
            'digits in a superscript': (int n) => 'A^{${'1' * n}}',
            'digits in a subscript': (int n) => 'A_{${'1' * n}}',
          };
      Duration fastestOf(String input) {
        Duration best = const Duration(days: 1);
        for (int i = 0; i < 5; i++) {
          final Stopwatch watch = Stopwatch()..start();
          translateMhchemToTex(input, isPhysicalUnits: false);
          if (watch.elapsed < best) {
            best = watch.elapsed;
          }
          if (best > const Duration(seconds: 1)) {
            break;
          }
        }
        return best;
      }

      inputs.forEach((String name, String Function(int) build) {
        fastestOf(build(1000));
        final Duration small = fastestOf(build(4000));
        final Duration large = fastestOf(build(32000));
        // Eight times the input takes 8 times as long, or 64 when quadratic.
        expect(
          large.inMicroseconds / small.inMicroseconds,
          lessThan(24),
          reason: '$name: $small, then $large',
        );
      });
    });
  });

  group('Chemistry in the exports', () {
    test('says each part once and none of the placeholders', () {
      String spoken(String tex) => mathNodeToSpokenText(parseTex(tex));
      expect(spoken(r'\ce{SO4^2-}'), 'S O sub 4 to the 2 minus');
      expect(
        spoken(r'\ce{^{227}_{90}Th+}'),
        'sub 9 0 to the 2 2 7 T h to the plus',
      );
      expect(spoken(r'\pu{kJ//mol}'), 'k J over m o l');
      expect(spoken(r'\mathchoice{a}{b}{c}{d}'), 'a');
      expect(spoken(r'x^{\phantom{2}}_{\phantom{i}} y'), 'x y');
    });

    test('writes one style of a choice and no width for a placeholder', () {
      final String fraction = mathNodeToMathMl(parseTex(r'\pu{kJ//mol}'));
      expect('<mfrac>'.allMatches(fraction), hasLength(1));
      expect(fraction, contains('<mstyle displaystyle="false"><mfrac>'));
      expect(
        '<mi>a</mi>'.allMatches(
          mathNodeToMathMl(parseTex(r'\mathchoice{a}{a}{a}{a}')),
        ),
        hasLength(1),
      );
      final String nuclide = mathNodeToMathMl(parseTex(r'\ce{^{227}_{90}Th}'));
      expect(
        nuclide,
        stringContainsInOrder(<String>['<mmultiscripts>', '<mprescripts/>']),
      );
      expect('>9</mn>'.allMatches(nuclide), hasLength(1));
      expect(
        mathNodeToMathMl(parseTex(r'\vphantom{A}\hphantom{B}\llap{C}')),
        allOf(
          contains('<mpadded width="0"><mphantom>'),
          contains('<mpadded height="0" depth="0"><mphantom>'),
          contains('<mpadded width="0" lspace="-1width">'),
        ),
      );
    });
  });
}

File _locateBundledFont() {
  const String relative =
      'packages/tex_math_flutter/assets/fonts/NewCMMath-Regular.otf';
  for (final String prefix in <String>['', '../../']) {
    final File file = File('$prefix$relative');
    if (file.existsSync()) {
      return file;
    }
  }
  throw StateError('Unable to locate the bundled math font');
}
