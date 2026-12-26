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

  /// Expects the glyphs of [tex] that stand for a character. The pieces a
  /// stretched arrow is built from carry none and are left out.
  void expectDrawn(
    String tex,
    List<_Placed> expected, {
    List<_Rect> rules = const <_Rect>[],
  }) {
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

  void expectRefused(String tex) => expect(
    () => engine.render(tex),
    throwsA(isA<TexMathSyntaxError>()),
    reason: tex,
  );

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

    test('refuse an unknown bond and mathematics that is not closed', () {
      expectRefused(r'\ce{A\bond{?}B}');
      expectRefused(r'\ce{A $x}');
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
      ]);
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
      ]);
    });

    test('read a label marked T as text with mathematics in it', () {
      expectDrawn(r'\ce{A ->T[$x$ y] B}', const <_Placed>[
        ('A', 0.00, 0.00, 1.0),
        ('𝑥', 1.30, 0.85, _script),
        ('\u00A0', 1.70, 0.85, _script),
        ('y', 1.94, 0.85, _script),
        ('B', 2.86, 0.00, 1.0),
      ]);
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

    test('draw each arrow with a glyph of the font', () {
      const Map<String, String> arrows = <String, String>{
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

  group('Chemistry in the exports', () {
    test('says each part once and none of the placeholders', () {
      String spoken(String tex) => mathNodeToSpokenText(parseTex(tex));
      expect(spoken(r'\ce{SO4^2-}'), 'S O sub 4 to the 2 minus');
      expect(
        spoken(r'\ce{^{227}_{90}Th+}'),
        'sub 9 0 to the 2 2 7 T h to the plus',
      );
      expect(spoken(r'\pu{kJ//mol}'), 'k J over m o l');
      expect(spoken(r'x^{\phantom{2}}_{\phantom{i}} y'), 'x y');
    });

    test('writes one style of a choice and no width for a placeholder', () {
      final String fraction = mathNodeToMathMl(parseTex(r'\pu{kJ//mol}'));
      expect('<mfrac>'.allMatches(fraction), hasLength(1));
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
      for (final int levels in <int>[20, 30, 40, 60]) {
        for (final String tex in <String>[
          nestedUnit(levels),
          nestedNuclide(levels),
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
          };
      Duration fastestOf(String input) {
        Duration best = const Duration(days: 1);
        for (int i = 0; i < 5; i++) {
          final Stopwatch watch = Stopwatch()..start();
          translateMhchemToTex(input, isPhysicalUnits: false);
          if (watch.elapsed < best) {
            best = watch.elapsed;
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

      expect(spoken(r'\mathchoice{a}{b}{c}{d}'), 'a');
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
      expect('<mn>9</mn>'.allMatches(nuclide), hasLength(1));
