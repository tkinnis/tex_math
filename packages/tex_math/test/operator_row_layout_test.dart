import 'dart:io';

import 'package:test/test.dart';
import 'package:tex_math/tex_math.dart';

/// Agreement with the pinned MathJax oracle, in ems.
const double _toleranceEm = 0.02;

/// Invisible FUNCTION APPLICATION operator placed after named functions.
const String _apply = '\u2061';

typedef _Placed = (String glyph, double xEm, double yEm);

void main() {
  late TexMathEngine engine;

  setUpAll(() {
    engine = TexMathEngine(
      font: MathFont.fromBytes(_locateBundledFont().readAsBytesSync()),
    );
  });

  DisplayList render(String tex, {bool inline = false}) => engine
      .render(
        tex,
        options: TexMathOptions(
          displayMode: inline
              ? TexMathDisplayMode.inline
              : TexMathDisplayMode.display,
        ),
      )
      .displayList;

  void expectDrawn(
    String tex,
    List<_Placed> expected, {
    bool inline = false,
    double? widthEm,
    double? heightEm,
    double? depthEm,
  }) {
    final DisplayList list = render(tex, inline: inline);
    final List<GlyphItem> glyphs = list.items.whereType<GlyphItem>().toList();
    expect(
      glyphs.map((GlyphItem g) => String.fromCharCode(g.codePoint)).toList(),
      expected.map((_Placed p) => p.$1).toList(),
      reason: 'glyphs of $tex',
    );
    for (int i = 0; i < expected.length; i++) {
      final (String glyph, double xEm, double yEm) = expected[i];
      if (glyph != _apply) {
        expect(
          glyphs[i].glyphId,
          isNot(0),
          reason: '$tex: no glyph for $glyph',
        );
      }
      expect(
        glyphs[i].xEm,
        closeTo(xEm, _toleranceEm),
        reason: '$tex: x of $glyph at $i',
      );
      expect(
        glyphs[i].yEm,
        closeTo(yEm, _toleranceEm),
        reason: '$tex: y of $glyph at $i',
      );
    }
    void expectMetric(String name, double actual, double? wanted) {
      if (wanted != null) {
        expect(actual, closeTo(wanted, _toleranceEm), reason: '$tex: $name');
      }
    }

    expectMetric('width', list.metrics.widthEm, widthEm);
    expectMetric('height', list.metrics.heightEm, heightEm);
    expectMetric('depth', list.metrics.depthEm, depthEm);
  }

  group('Commands inside an operator name', () {
    test('a thin space separates the words of the name', () {
      const List<_Placed> argMin = <_Placed>[
        ('a', 0.0, 0.0),
        ('r', 0.5, 0.0),
        ('g', 0.892, 0.0),
        ('m', 1.559, 0.0),
        ('i', 2.392, 0.0),
        ('n', 2.670, 0.0),
        (_apply, 3.226, 0.0),
        ('𝑥', 3.393, 0.0),
      ];
      expectDrawn(r'\operatorname{arg\,min} x', argMin, widthEm: 3.965);
      expectDrawn(r'\operatorname*{arg\,min} x', argMin, widthEm: 3.965);
      expectDrawn(
        r'\DeclareMathOperator{\argmin}{arg\,min} \argmin x',
        argMin,
        widthEm: 3.965,
      );
    });

    test('a font command sets the letters of the name', () {
      const List<_Placed> cov = <_Placed>[
        ('𝐂', 0.0, 0.0),
        ('𝐨', 0.831, 0.0),
        ('𝐯', 1.406, 0.0),
        (_apply, 2.013, 0.0),
        ('𝑋', 2.180, 0.0),
      ];
      expectDrawn(r'\operatorname{\mathbf{Cov}} X', cov);
      expectDrawn(r'\operatorname{\bf Cov} X', cov);
      expectDrawn(r'\DeclareMathOperator{\Cov}{\mathbf{Cov}} \Cov X', cov);
      expectDrawn(r'\operatorname{\textbf{Co}v} x', <_Placed>[
        ('𝐂', 0.0, 0.0),
        ('𝐨', 0.831, 0.0),
        ('v', 1.406, 0.0),
        (_apply, 1.934, 0.0),
        ('𝑥', 2.101, 0.0),
      ]);
    });

    test('scripts, symbols and macros draw as mathematics', () {
      expectDrawn(r'\operatorname{x^2} y', <_Placed>[
        ('x', 0.0, 0.0),
        ('2', 0.528, 0.363),
        (_apply, 0.950, 0.0),
        ('𝑦', 1.117, 0.0),
      ]);
      expectDrawn(r'\newcommand{\nm}{op}\operatorname{\nm} y', <_Placed>[
        ('o', 0.0, 0.0),
        ('p', 0.5, 0.0),
        (_apply, 1.056, 0.0),
        ('𝑦', 1.223, 0.0),
      ]);
      expectDrawn(r'\operatorname{\Gamma x} x', <_Placed>[
        ('Γ', 0.0, 0.0),
        ('x', 0.625, 0.0),
        (_apply, 1.153, 0.0),
        ('𝑥', 1.320, 0.0),
      ]);
    });

    test('spaces are ignored and a hyphen is a letter', () {
      expectDrawn(r'\operatorname{a - b} x', <_Placed>[
        ('a', 0.0, 0.0),
        ('-', 0.5, 0.0),
        ('b', 0.833, 0.0),
        (_apply, 1.389, 0.0),
        ('𝑥', 1.556, 0.0),
      ]);
      expectDrawn(r'\operatorname{a - \mathrm{b}} x', <_Placed>[
        ('a', 0.0, 0.0),
        ('-', 0.5, 0.0),
        ('b', 0.833, 0.0),
        (_apply, 1.389, 0.0),
        ('𝑥', 1.556, 0.0),
      ]);
    });

    test('an unknown command in the name is refused', () {
      expect(
        () => render(r'\operatorname{\nosuchcommand} x'),
        throwsA(
          isA<TexMathSyntaxError>().having(
            (TexMathSyntaxError e) => e.errorClass,
            'errorClass',
            TexMathErrorClass.undefinedControlSequence,
          ),
        ),
      );
    });

    test('an enclosing alphabet leaves the name upright', () {
      expectDrawn(r'\mathbf{\operatorname{Cov}}', <_Placed>[
        ('C', 0.0, 0.0),
        ('o', 0.722, 0.0),
        ('v', 1.222, 0.0),
      ]);
      expectDrawn(r'\boldsymbol{\operatorname{Cov}}', <_Placed>[
        ('𝐂', 0.0, 0.0),
        ('𝐨', 0.831, 0.0),
        ('𝐯', 1.406, 0.0),
      ]);
    });

    test('exports speak the name and keep its markup', () {
      const String tex = r'\operatorname{\mathbf{Cov}} X';
      expect(engine.toSpokenText(tex), 'Cov X');
      expect(engine.toMathMl(tex), contains('mathvariant="bold"'));
      expect(engine.toMathMl(tex), isNot(contains(r'\mathbf')));
    });
  });

  group('Limits above and below an operator', () {
    test('mathop with explicit limits stacks its scripts', () {
      const List<_Placed> stacked = <_Placed>[
        ('𝑥', 0.0, 0.0),
        ('𝑎', 0.106, -0.600),
        ('𝑏', 0.136, 0.650),
        (_apply, 0.572, 0.0),
        ('𝑦', 0.739, 0.0),
      ];
      expectDrawn(r'\mathop{x}\limits_a^b y', stacked);
      expectDrawn(r'\mathop{x}\limits_a^b y', stacked, inline: true);
      expectDrawn(r'\mathop{x}_a^b y', stacked);
      expectDrawn(r'\mathop{x}_a\limits^b y', stacked, inline: true);
      expectDrawn(r'\mathop{\rm lim}\limits_x y', <_Placed>[
        ('l', 0.0, 0.0),
        ('i', 0.278, 0.0),
        ('m', 0.556, 0.0),
        ('𝑥', 0.492, -0.600),
        (_apply, 1.389, 0.0),
        ('𝑦', 1.556, 0.0),
      ], depthEm: 0.708);
    });

    test('mathop without explicit limits follows the style', () {
      const List<_Placed> beside = <_Placed>[
        ('𝑥', 0.0, 0.0),
        ('𝑎', 0.572, -0.247),
        (_apply, 0.998, 0.0),
        ('𝑦', 1.165, 0.0),
      ];
      expectDrawn(r'\mathop{x}_a y', beside, inline: true);
      expectDrawn(r'\mathop{x}\nolimits_a y', beside);
    });

    test('underset and overset stack over a named operator', () {
      const List<_Placed> argmin = <_Placed>[
        ('a', 0.0, 0.0),
        ('r', 0.5, 0.0),
        ('g', 0.892, 0.0),
        ('m', 1.392, 0.0),
        ('i', 2.225, 0.0),
        ('n', 2.503, 0.0),
        ('𝑥', 1.327, -0.806),
        ('𝑓', 3.226, 0.0),
      ];
      expectDrawn(
        r'\underset{x}{\operatorname{argmin}} f',
        argmin,
        depthEm: 0.914,
      );
      expectDrawn(
        r'\underset{x}{\operatorname{argmin}} f',
        argmin,
        inline: true,
        depthEm: 0.914,
      );
      expectDrawn(r'\underset{x}{\operatorname*{argmin}} f', argmin);
      expectDrawn(r'\overunderset{a}{b}{\operatorname{g}} f', <_Placed>[
        ('g', 0.0, 0.0),
        ('𝑏', 0.098, -0.864),
        ('𝑎', 0.063, 0.653),
        ('𝑓', 0.667, 0.0),
      ]);
      expectDrawn(r'\underset{a}{\sum} x', <_Placed>[
        ('∑', 0.0, 0.0),
        ('𝑎', 0.340, -0.850),
        ('𝑥', 1.223, 0.0),
      ], inline: true);
    });

    test('a script after underset or overset goes beside the stack', () {
      expectDrawn(r'\underset{a}{X}^2', <_Placed>[
        ('𝑋', 0.0, 0.0),
        ('𝑎', 0.203, -0.600),
        ('2', 0.828, 0.433),
      ]);
      expectDrawn(r'\overset{a}{X}_b', <_Placed>[
        ('𝑋', 0.0, 0.0),
        ('𝑎', 0.256, 0.883),
        ('𝑏', 0.808, -0.247),
      ]);
      expect(
        () => render(r'\overunderset{a}{b}{X}^c'),
        throwsA(
          isA<TexMathSyntaxError>().having(
            (TexMathSyntaxError e) => e.errorClass,
            'errorClass',
            TexMathErrorClass.doubleScript,
          ),
        ),
      );
    });

    test('explicit limits hold in inline style for every operator', () {
      expectDrawn(r'\sum\limits_a x', <_Placed>[
        ('∑', 0.0, 0.0),
        ('𝑎', 0.340, -0.850),
        ('𝑥', 1.223, 0.0),
      ], inline: true);
      expectDrawn(r'\lim\limits_x y', <_Placed>[
        ('l', 0.0, 0.0),
        ('i', 0.278, 0.0),
        ('m', 0.556, 0.0),
        ('𝑥', 0.492, -0.600),
        ('𝑦', 1.556, 0.0),
      ], inline: true);
      expectDrawn(r'{\sum}\limits_a x', <_Placed>[
        ('∑', 0.0, 0.0),
        ('𝑎', 0.340, -0.850),
        ('𝑥', 1.056, 0.0),
      ], inline: true);
    });

    test('limits after an unstarred operator name stay at its side', () {
      expectDrawn(r'\operatorname{op}\limits_x y', <_Placed>[
        ('o', 0.0, 0.0),
        ('p', 0.5, 0.0),
        ('𝑥', 1.056, -0.394),
        (_apply, 1.512, 0.0),
        ('𝑦', 1.679, 0.0),
      ]);
    });

    test('limits on something other than an operator are refused', () {
      for (final String tex in <String>[
        r'x\limits_a',
        r'\mathrm{x}\limits_a',
        r'\mathbin{X}\limits_a',
        r'\bigl(\limits_a',
        r'\frac{a}{b}\limits_a',
        r'\underset{x}{X}\limits_a',
        r'\xrightarrow{a}\limits_b',
      ]) {
        expect(
          () => render(tex),
          throwsA(
            isA<TexMathSyntaxError>().having(
              (TexMathSyntaxError e) => e.errorClass,
              'errorClass',
              TexMathErrorClass.syntaxError,
            ),
          ),
          reason: tex,
        );
      }
    });

    test('exports fix the limits that do not move', () {
      expect(
        engine.toMathMl(r'\sum\limits_a x'),
        contains('<munder><mo movablelimits="false">∑</mo>'),
      );
      expect(
        engine.toMathMl(r'\underset{a}{\sum} x'),
        contains('<munder><mo movablelimits="false">∑</mo>'),
      );
      expect(engine.toSpokenText(r'\mathop{\rm lim}_x y'), 'lim from x y');
    });
  });

  group('Line breaks outside an alignment environment', () {
    test('each line is a centred row under the one before', () {
      const List<_Placed> rows = <_Placed>[
        ('𝑎', 0.379, 0.0),
        ('𝑏', 0.0, -1.2),
        ('𝑏', 0.429, -1.2),
        ('𝑏', 0.858, -1.2),
      ];
      for (final String tex in <String>[
        r'a \\ bbb',
        r'a \\* bbb',
        r'{a \\ bbb}',
        r'\textstyle a \\ bbb',
        r'\begin{equation*} a \\ bbb \end{equation*}',
        r'\begin{displaymath} a \\ bbb \end{displaymath}',
      ]) {
        expectDrawn(tex, rows, widthEm: 1.287, heightEm: 0.75, depthEm: 1.45);
      }
    });

    test('inline lines start together with no leading drawn', () {
      expectDrawn(
        r'a \\ bbb \\ c',
        <_Placed>[
          ('𝑎', 0.0, 0.0),
          ('𝑏', 0.0, -1.0),
          ('𝑏', 0.429, -1.0),
          ('𝑏', 0.858, -1.0),
          ('𝑐', 0.0, -2.0),
        ],
        inline: true,
        widthEm: 1.287,
        heightEm: 0.75,
        depthEm: 2.65,
      );
    });

    test('a bracketed length replaces the space between two lines', () {
      expectDrawn(r'a \\[6pt] a', <_Placed>[
        ('𝑎', 0.0, 0.0),
        ('𝑎', 0.0, -1.6),
      ], depthEm: 1.85);
      expectDrawn(r'a \\[-3pt] a', <_Placed>[
        ('𝑎', 0.0, 0.0),
        ('𝑎', 0.0, -0.7),
      ], depthEm: 0.95);
      expectDrawn(
        r'a \\[-30pt] a',
        <_Placed>[('𝑎', 0.0, 0.0), ('𝑎', 0.0, 2.0)],
        heightEm: 2.75,
        depthEm: 0.25,
      );
    });

    test('an empty line keeps its place', () {
      expectDrawn(r'a \\', <_Placed>[('𝑎', 0.0, 0.0)], depthEm: 1.45);
      expectDrawn(
        r'\\ a',
        <_Placed>[('𝑎', 0.0, -1.2)],
        heightEm: 0.75,
        depthEm: 1.45,
      );
      expectDrawn(r'a \\ \\ a', <_Placed>[
        ('𝑎', 0.0, 0.0),
        ('𝑎', 0.0, -2.4),
      ], depthEm: 2.65);
    });

    test('spacing around an operator stops at the end of its line', () {
      expectDrawn(r'a + b \\ + c', <_Placed>[
        ('𝑎', 0.0, 0.0),
        ('+', 0.751, 0.0),
        ('𝑏', 1.751, 0.0),
        ('+', 0.374, -1.2),
        ('𝑐', 1.374, -1.2),
      ]);
      expectDrawn(r'x \\ \; = b', <_Placed>[
        ('𝑥', 0.734, 0.0),
        ('=', 0.556, -1.2),
        ('𝑏', 1.612, -1.2),
      ]);
    });

    test('a group, a colour and an alphabet carry the lines out', () {
      expectDrawn(r'\textcolor{red}{a \\ bbb} c', <_Placed>[
        ('𝑎', 0.596, 0.0),
        ('𝑏', 0.0, -1.2),
        ('𝑏', 0.429, -1.2),
        ('𝑏', 0.858, -1.2),
        ('𝑐', 1.287, -1.2),
      ]);
      expectDrawn(r'\mathrm{a \\ bbb} c', <_Placed>[
        ('a', 0.800, 0.0),
        ('b', 0.0, -1.2),
        ('b', 0.556, -1.2),
        ('b', 1.112, -1.2),
        ('𝑐', 1.668, -1.2),
      ]);
      final List<GlyphItem> colored = render(
        r'\textcolor{red}{a \\ b} c',
      ).items.whereType<GlyphItem>().toList();
      expect(colored.map((GlyphItem g) => g.customColor).toList(), <int?>[
        0xFFFF0000,
        0xFFFF0000,
        null,
      ]);
    });

    test('a size, style or colour switch ends with its line', () {
      expectDrawn(r'\Large a \\ b', <_Placed>[
        ('𝑎', 0.0, 0.0),
        ('𝑏', 0.103, -1.2),
      ], widthEm: 0.635);
      expectDrawn(r'\Large \bf a \\ b', <_Placed>[
        ('𝐚', 0.0, 0.0),
        ('𝐛', 0.016, -1.2),
      ]);
      final List<GlyphItem> colored = render(
        r'\color{red} a \\ b',
      ).items.whereType<GlyphItem>().toList();
      expect(colored.map((GlyphItem g) => g.customColor).toList(), <int?>[
        0xFFFF0000,
        null,
      ]);
    });

    test('an infix fraction ends with its line', () {
      final DisplayList list = render(r'{a \over b \\ c}');
      expect(list.items.whereType<RuleItem>(), hasLength(1));
      expect(
        list.items.whereType<RuleItem>().single.widthEm,
        closeTo(0.729, 0.02),
      );
      expectDrawn(r'{a \over b \\ c}', <_Placed>[
        ('𝑎', 0.220, 0.676),
        ('𝑏', 0.270, -0.686),
        ('𝑐', 0.268, -1.647),
      ]);
    });

    test('a fraction ends with its line after an alphabet switch', () {
      expectDrawn(r'a \over \rm b \\ c', <_Placed>[
        ('𝑎', 0.234, 0.676),
        ('b', 0.220, -0.686),
        ('c', 0.276, -1.647),
      ]);
      expectDrawn(r'{a \over \bf b \\ c}', <_Placed>[
        ('𝑎', 0.275, 0.676),
        ('𝐛', 0.220, -0.686),
        ('𝐜', 0.284, -1.642),
      ]);
      expectDrawn(r'a \over \rm b \bf c \\ d', <_Placed>[
        ('𝑎', 0.489, 0.676),
        ('b', 0.220, -0.686),
        ('𝐜', 0.776, -0.686),
        ('𝐝', 0.434, -1.647),
      ]);
      double barOf(String tex) =>
          render(tex).items.whereType<RuleItem>().single.widthEm;
      expect(barOf(r'a \over \rm b \\ c'), closeTo(0.756, _toleranceEm));
      expect(barOf(r'{a \over \bf b \\ c}'), closeTo(0.839, _toleranceEm));
    });

    test('a fraction takes the whole group around a switch', () {
      expectDrawn(r'a \rm b \over c', <_Placed>[
        ('𝑎', 0.220, 0.676),
        ('b', 0.749, 0.676),
        ('c', 0.540, -0.686),
      ], widthEm: 1.525);
      expectDrawn(r'a \displaystyle b \over c', <_Placed>[
        ('𝑎', 0.220, 0.676),
        ('𝑏', 0.749, 0.676),
        ('𝑐', 0.482, -0.686),
      ], widthEm: 1.398);
      final List<GlyphItem> sized = render(
        r'\Large a \over b',
      ).items.whereType<GlyphItem>().toList();
      expect(sized.map((GlyphItem g) => g.scaleX).toList(), <double>[1.2, 1.0]);
      final List<GlyphItem> colored = render(
        r'\color{red} a \over b',
      ).items.whereType<GlyphItem>().toList();
      expect(colored.map((GlyphItem g) => g.customColor).toList(), <int?>[
        0xFFFF0000,
        null,
      ]);
      expect(
        () => render(r'a \over \rm b \over c'),
        throwsA(isA<TexMathSyntaxError>()),
      );
    });

    test('a container keeps the lines inside it', () {
      expectDrawn(r'\frac{a \\ bbb}{c}', <_Placed>[
        ('𝑎', 0.599, 1.840),
        ('𝑏', 0.220, 0.640),
        ('𝑏', 0.649, 0.640),
        ('𝑏', 1.078, 0.640),
        ('𝑐', 0.647, -0.686),
      ]);
      expectDrawn(r'\underset{x}{X \\ yyy}', <_Placed>[
        ('𝑋', 0.0, 0.0),
        ('𝑦', 0.0, -1.2),
        ('𝑦', 0.490, -1.2),
        ('𝑦', 0.980, -1.2),
        ('𝑥', 0.533, -2.050),
      ]);
      final List<GlyphItem> root = render(
        r'\sqrt{a \\ bbb}',
      ).items.whereType<GlyphItem>().toList();
      final GlyphItem a = root.firstWhere(
        (GlyphItem g) => g.codePoint == '𝑎'.runes.single,
      );
      final GlyphItem b = root.firstWhere(
        (GlyphItem g) => g.codePoint == '𝑏'.runes.single,
      );
      expect(a.xEm, closeTo(b.xEm, 1e-9));
      expect(a.yEm - b.yEm, closeTo(1.2, _toleranceEm));
      expect(
        b.yEm,
        closeTo(0.0, 1e-9),
        reason: 'the last line is on the baseline',
      );
    });

    test('a tag sits level with the first line', () {
      final List<GlyphItem> glyphs = render(
        r'\begin{equation} a \\ b \tag{1} \end{equation}',
      ).items.whereType<GlyphItem>().toList();
      expect(glyphs.map((GlyphItem g) => g.yEm).toList(), <Matcher>[
        closeTo(0.0, 1e-9),
        closeTo(-1.2, _toleranceEm),
        closeTo(0.0, 1e-9),
        closeTo(0.0, 1e-9),
        closeTo(0.0, 1e-9),
      ]);
    });

    test('exports keep the lines apart', () {
      expect(
        engine.toMathMl(r'a \\[6pt] b'),
        contains('<mspace linebreak="newline"/>'),
      );
    });

    test('a misplaced cr is refused', () {
      expect(
        () => render(r'\begin{equation} a \cr b \end{equation}'),
        throwsA(
          isA<TexMathSyntaxError>().having(
            (TexMathSyntaxError e) => e.errorClass,
            'errorClass',
            TexMathErrorClass.misplacedNewline,
          ),
        ),
      );
    });
  });

  group('Row spacing in brackets', () {
    void expectRows(String tex, List<double> baselines) {
      final List<GlyphItem> glyphs = render(
        tex,
      ).items.whereType<GlyphItem>().toList();
      expect(glyphs.map((GlyphItem g) => g.yEm).toList(), <Matcher>[
        for (final double y in baselines) closeTo(y, _toleranceEm),
      ], reason: tex);
    }

    test('a length is added to the gap between two rows', () {
      expectDrawn(
        r'\begin{matrix} a \\[6pt] b \end{matrix}',
        <_Placed>[('𝑎', 0.0, 1.0), ('𝑏', 0.050, -1.0)],
        heightEm: 1.75,
        depthEm: 1.25,
      );
      expectRows(r'\begin{aligned} a \\[6pt] b \end{aligned}', <double>[
        0.95,
        -0.95,
      ]);
      expectRows(r'\begin{array}{c} a \\[1,5em] b \\ c \end{array}', <double>[
        2.15,
        -0.75,
        -2.15,
      ]);
      expectRows(r'\begin{matrix} a \\*[ 6 pt ] b \end{matrix}', <double>[
        1.0,
        -1.0,
      ]);
    });

    test('a negative length closes the gap and never overlaps the rows', () {
      expectRows(r'\begin{matrix} a \\[-2pt] b \end{matrix}', <double>[
        0.6,
        -0.6,
      ]);
      expectRows(r'\begin{matrix} a \\[-30pt] b \end{matrix}', <double>[
        0.5,
        -0.5,
      ]);
    });

    test('a horizontal rule stays in the middle of the widened gap', () {
      final DisplayList plain = render(
        r'\begin{array}{c} a \\ \hline b \end{array}',
      );
      final DisplayList spaced = render(
        r'\begin{array}{c} a \\[6pt] \hline b \end{array}',
      );
      final RuleItem plainRule = plain.items.whereType<RuleItem>().single;
      final RuleItem spacedRule = spaced.items.whereType<RuleItem>().single;
      expect(spacedRule.yEm, closeTo(plainRule.yEm, 1e-9));
      expect(
        spaced.metrics.heightEm - plain.metrics.heightEm,
        closeTo(0.3, 1e-9),
      );
      expect(
        spaced.metrics.depthEm - plain.metrics.depthEm,
        closeTo(0.3, 1e-9),
      );
    });

    test('a length after the last row draws nothing', () {
      expectRows(r'\begin{matrix} a \\ b \\[6pt] \end{matrix}', <double>[
        0.7,
        -0.7,
      ]);
    });

    test('small rows take the length in their own size', () {
      double pitch(String tex) {
        final List<GlyphItem> glyphs = render(
          tex,
        ).items.whereType<GlyphItem>().toList();
        return glyphs.first.yEm - glyphs.last.yEm;
      }

      expect(
        pitch(r'\substack{a \\[10pt] a}') - pitch(r'\substack{a \\ a}'),
        closeTo(0.7, 1e-9),
      );
      expect(
        pitch(r'\begin{smallmatrix} a \\[10pt] a \end{smallmatrix}') -
            pitch(r'\begin{smallmatrix} a \\ a \end{smallmatrix}'),
        closeTo(0.7, 1e-9),
      );
      expect(
        pitch(r'\begin{CD} A \\[10pt] A \end{CD}') -
            pitch(r'\begin{CD} A \\ A \end{CD}'),
        closeTo(1.0, 1e-9),
      );
    });

    test('a bracket or star after a space belongs to the next row', () {
      expectDrawn(r'\begin{aligned} a \\ [b,c] \end{aligned}', <_Placed>[
        ('𝑎', 1.334, 0.65),
        ('[', 0.0, -0.65),
        ('𝑏', 0.278, -0.65),
        (',', 0.707, -0.65),
        ('𝑐', 1.152, -0.65),
        (']', 1.585, -0.65),
      ]);
      expect(
        render(r'\substack{a \\ *b}').items.whereType<GlyphItem>(),
        hasLength(3),
      );
      expect(
        render(r'\substack{a \\* b}').items.whereType<GlyphItem>(),
        hasLength(2),
      );
    });

    test('a bracket that is not a length is refused', () {
      for (final String tex in <String>[
        r'\begin{matrix} a \\[wide] b \end{matrix}',
        r'\begin{matrix} a \\[6dd] b \end{matrix}',
        r'\substack{a \\[wide] b}',
        r'a \\[6sp] b',
      ]) {
        expect(
          () => render(tex),
          throwsA(
            isA<TexMathSyntaxError>().having(
              (TexMathSyntaxError e) => e.errorClass,
              'errorClass',
              TexMathErrorClass.misplacedNewline,
            ),
          ),
          reason: tex,
        );
      }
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
