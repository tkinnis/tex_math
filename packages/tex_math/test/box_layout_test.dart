import 'dart:io';

import 'package:test/test.dart';
import 'package:tex_math/tex_math.dart';

/// Agreement with the pinned MathJax oracle, in ems.
const double _toleranceEm = 0.02;

/// Length of a dash in a dashed table line, and of the gap after it, in ems.
const double _dashEm = 0.14;

typedef _Placed = (String glyph, double xEm, double yEm);
typedef _Rect = (double xEm, double yEm, double widthEm, double heightEm);

void main() {
  late TexMathEngine engine;
  late double ruleThicknessEm;

  setUpAll(() {
    final MathFont font = MathFont.fromBytes(
      _locateBundledFont().readAsBytesSync(),
    );
    ruleThicknessEm =
        font.mathTable!.constants.fractionRuleThickness / font.unitsPerEm;
    engine = TexMathEngine(font: font);
  });

  DisplayList render(String tex) => engine.render(tex).displayList;

  List<RuleItem> rulesOf(DisplayList list) =>
      list.items.whereType<RuleItem>().toList();

  void expectGlyphs(String tex, List<_Placed> expected) {
    final List<GlyphItem> glyphs = render(
      tex,
    ).items.whereType<GlyphItem>().toList();
    expect(
      glyphs.map((GlyphItem g) => String.fromCharCode(g.codePoint)).toList(),
      expected.map((_Placed p) => p.$1).toList(),
      reason: 'glyphs of $tex',
    );
    for (int i = 0; i < expected.length; i++) {
      final (String glyph, double xEm, double yEm) = expected[i];
      expect(glyphs[i].glyphId, isNot(0), reason: '$tex: no glyph for $glyph');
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
  }

  void expectRules(String tex, List<_Rect> expected) {
    final List<RuleItem> rules = rulesOf(render(tex));
    expect(rules, hasLength(expected.length), reason: 'rules of $tex');
    for (int i = 0; i < expected.length; i++) {
      final (double x, double y, double width, double height) = expected[i];
      expect(rules[i].xEm, closeTo(x, _toleranceEm), reason: '$tex: x of $i');
      expect(rules[i].yEm, closeTo(y, _toleranceEm), reason: '$tex: y of $i');
      expect(
        rules[i].widthEm,
        closeTo(width, _toleranceEm),
        reason: '$tex: width of $i',
      );
      expect(
        rules[i].heightEm,
        closeTo(height, _toleranceEm),
        reason: '$tex: height of $i',
      );
      expect(rules[i].strokeWidthEm, isNull);
    }
  }

  void expectMetrics(
    String tex, {
    double? widthEm,
    double? heightEm,
    double? depthEm,
  }) {
    final DisplayMetrics metrics = render(tex).metrics;
    void check(String name, double actual, double? wanted) {
      if (wanted != null) {
        expect(actual, closeTo(wanted, _toleranceEm), reason: '$tex: $name');
      }
    }

    check('width', metrics.widthEm, widthEm);
    check('height', metrics.heightEm, heightEm);
    check('depth', metrics.depthEm, depthEm);
  }

  void expectRefused(String tex, TexMathErrorClass errorClass) {
    expect(
      () => render(tex),
      throwsA(
        isA<TexMathError>().having(
          (TexMathError e) => e.errorClass,
          'errorClass',
          errorClass,
        ),
      ),
      reason: tex,
    );
  }

  group('Dashed lines in a table', () {
    /// Checks that [dashes] cover the same stretch as the solid [line].
    void expectDashesAlong(
      List<RuleItem> dashes,
      RuleItem line, {
      required bool vertical,
    }) {
      double startOf(RuleItem r) => vertical ? r.yEm : r.xEm;
      double lengthOf(RuleItem r) => vertical ? r.heightEm : r.widthEm;
      final double lineEnd = startOf(line) + lengthOf(line);

      expect(dashes.length, greaterThan(3));
      for (int i = 0; i < dashes.length; i++) {
        final RuleItem dash = dashes[i];
        expect(
          startOf(dash),
          closeTo(startOf(line) + i * 2 * _dashEm, 1e-9),
          reason: 'start of dash $i',
        );
        expect(
          vertical ? dash.widthEm : dash.heightEm,
          closeTo(ruleThicknessEm, 1e-9),
        );
        expect(
          vertical ? dash.xEm : dash.yEm,
          closeTo(vertical ? line.xEm : line.yEm, 1e-9),
        );
        if (i + 1 < dashes.length) {
          expect(lengthOf(dash), closeTo(_dashEm, 1e-9));
        }
      }
      final double end = startOf(dashes.last) + lengthOf(dashes.last);
      expect(end, lessThanOrEqualTo(lineEnd + 1e-9));
      expect(end, greaterThan(lineEnd - _dashEm - 1e-9));
    }

    test('a colon and hdashline draw dashes where solid lines would be', () {
      final DisplayList dashed = render(
        r'\begin{array}{c:c}A&B\\ \hdashline C&D\end{array}',
      );
      final DisplayList solid = render(
        r'\begin{array}{c|c}A&B\\ \hline C&D\end{array}',
      );
      final List<RuleItem> solidRules = rulesOf(solid);
      expect(solidRules, hasLength(2));
      final RuleItem horizontal = solidRules.firstWhere(
        (RuleItem r) => r.widthEm > r.heightEm,
      );
      final RuleItem vertical = solidRules.firstWhere(
        (RuleItem r) => r.heightEm > r.widthEm,
      );

      bool lies(RuleItem r) => (r.yEm - horizontal.yEm).abs() < 1e-9;
      expectDashesAlong(
        rulesOf(dashed).where(lies).toList(),
        horizontal,
        vertical: false,
      );
      expectDashesAlong(
        rulesOf(dashed).where((RuleItem r) => !lies(r)).toList(),
        vertical,
        vertical: true,
      );
      expect(
        dashed.items.whereType<GlyphItem>().map(
          (GlyphItem g) => (g.xEm, g.yEm),
        ),
        solid.items.whereType<GlyphItem>().map((GlyphItem g) => (g.xEm, g.yEm)),
      );
      expect(dashed.metrics, solid.metrics);
    });

    test('dashed lines stand at the outer edges too', () {
      final List<RuleItem> dashes = rulesOf(
        render(
          r'\begin{array}{:c:}\hdashline \int\\ b\\ \hdashline\end{array}',
        ),
      );
      final List<RuleItem> solid = rulesOf(
        render(r'\begin{array}{|c|}\hline \int\\ b\\ \hline\end{array}'),
      );
      expect(solid, hasLength(4));
      for (final RuleItem line in solid) {
        final bool vertical = line.heightEm > line.widthEm;
        expectDashesAlong(
          dashes
              .where(
                (RuleItem r) => vertical
                    ? (r.xEm - line.xEm).abs() < 1e-9 &&
                          (r.widthEm - ruleThicknessEm).abs() < 1e-9
                    : (r.yEm - line.yEm).abs() < 1e-9 &&
                          (r.heightEm - ruleThicknessEm).abs() < 1e-9,
              )
              .toList(),
          line,
          vertical: vertical,
        );
      }
    });

    test('adjacent column lines keep their number, order and pattern', () {
      List<double> distinctX(String spec, {required bool dashed}) {
        final Set<double> found = <double>{
          for (final RuleItem r in rulesOf(
            render('\\begin{array}{$spec}A&B\\end{array}'),
          ))
            if ((r.heightEm <= _dashEm + 1e-9) == dashed) r.xEm,
        };
        return found.toList()..sort();
      }

      expect(distinctX('c::c', dashed: true), hasLength(2));
      expect(distinctX('c::c', dashed: false), isEmpty);
      expect(distinctX('c|||c', dashed: false), hasLength(3));
      expect(
        distinctX('c|:c', dashed: false).single,
        lessThan(distinctX('c|:c', dashed: true).single),
      );
      expect(
        distinctX('c:|c', dashed: false).single,
        greaterThan(distinctX('c:|c', dashed: true).single),
      );
    });

    test('of two different row lines the last is drawn', () {
      int count(String lines) =>
          rulesOf(render('\\begin{array}{c}a\\\\ $lines b\\end{array}')).length;
      expect(count(r'\hdashline'), greaterThan(3));
      expect(count(r'\hline\hdashline'), count(r'\hdashline'));
      expect(count(r'\hdashline\hdashline'), count(r'\hdashline'));
      expect(count(r'\hdashline\hline'), 1);
      expect(count(r'\hline\hline'), 2);
    });

    test('a line too long for the output budget is refused', () {
      expect(
        () => render(r'\begin{array}{c:c}a&b\\[9999999999em]c&d\end{array}'),
        throwsA(
          isA<TexMathBudgetError>().having(
            (TexMathBudgetError e) => e.budgetName,
            'budgetName',
            'maxOutputItems',
          ),
        ),
      );
    });
  });

  group('Text in a coloured or framed box', () {
    const double pad = 0.30;

    test('dollars set mathematics inside colorbox', () {
      expectGlyphs(r'\colorbox{yellow}{$z$}', <_Placed>[('𝑧', pad, 0.0)]);
      final RuleItem fill = rulesOf(render(r'\colorbox{yellow}{$z$}')).single;
      expect(fill.customColor, 0xFFFFFF00);
      expect(fill.xEm, closeTo(0.0, 1e-9));
      expect(fill.widthEm, closeTo(2 * pad + 0.467, _toleranceEm));

      expectGlyphs(r'\colorbox{yellow}{a $z^2$ b}', <_Placed>[
        ('a', pad, 0.0),
        ('\u00A0', pad + 0.5, 0.0),
        ('𝑧', pad + 0.832, 0.0),
        ('2', pad + 1.327, 0.363),
        ('\u00A0', pad + 1.733, 0.0),
        ('b', pad + 2.065, 0.0),
      ]);
    });

    test('letters outside the dollars are upright text', () {
      expectGlyphs(r'\colorbox{yellow}{z}', <_Placed>[('z', pad, 0.0)]);
      expectGlyphs(r'\fbox{$x$ a}', <_Placed>[
        ('𝑥', 0.267, 0.0),
        ('\u00A0', 0.839, 0.0),
        ('a', 1.171, 0.0),
      ]);
    });

    test('fcolorbox draws a filled background and a frame', () {
      final DisplayList list = render(r'\fcolorbox{red}{yellow}{$z$}');
      final List<RuleItem> rules = rulesOf(list);
      expect(rules, hasLength(2));
      expect(rules.first.strokeWidthEm, isNull);
      expect(rules.first.customColor, 0xFFFFFF00);
      expect(rules.last.strokeWidthEm, greaterThan(0));
      expect(rules.last.customColor, 0xFFFF0000);
      expect(
        String.fromCharCode(list.items.whereType<GlyphItem>().single.codePoint),
        '𝑧',
      );
    });

    test('a box alone in a cell keeps its own size', () {
      final RuleItem alone = rulesOf(render(r'\colorbox{red}{a}')).single;
      final RuleItem inCell = rulesOf(
        render(r'\begin{array}{c}\colorbox{red}{a}\\bbbbbb\end{array}'),
      ).single;
      expect(inCell.widthEm, closeTo(alone.widthEm, 1e-9));
      expect(inCell.heightEm, closeTo(alone.heightEm, 1e-9));
      // `\cellcolor` still fills the whole cell.
      expect(
        rulesOf(
          render(r'\begin{array}{c}\cellcolor{red}a\\bbbbbb\end{array}'),
        ).single.widthEm,
        greaterThan(alone.widthEm + 1.0),
      );
    });

    test('a box holds a box, in text as in mathematics', () {
      final List<RuleItem> rules = rulesOf(
        render(r'\text{\colorbox{red}{\colorbox{yellow}{a}}}'),
      );
      expect(rules.map((RuleItem r) => r.customColor), <int>[
        0xFFFF0000,
        0xFFFFFF00,
      ]);
      expect(rules.last.xEm, closeTo(pad, 1e-9));
    });

    test('mathematics without dollars is refused', () {
      expectRefused(r'\colorbox{yellow}{x^2}', TexMathErrorClass.syntaxError);
      expectRefused(r'\colorbox{yellow}{$z}', TexMathErrorClass.syntaxError);
      expectRefused(
        r'\fcolorbox{red}{blue}{x_2}',
        TexMathErrorClass.syntaxError,
      );
    });
  });

  group('Rules, raised boxes and struts', () {
    test('rule draws a filled rectangle on the baseline', () {
      expectRules(r'\rule{1em}{2pt}', <_Rect>[(0, 0, 1, 0.2)]);
      expectMetrics(r'\rule{1em}{2pt}', widthEm: 1, heightEm: 0.2, depthEm: 0);
      expectRules(r'\rule1em2pt', <_Rect>[(0, 0, 1, 0.2)]);
      expectRules(r'a\rule{1em}{1em}+b', <_Rect>[(0.529, 0, 1, 1)]);
      expectGlyphs(r'a\rule{1em}{1em}+b', <_Placed>[
        ('𝑎', 0, 0),
        ('+', 1.751, 0),
        ('𝑏', 2.751, 0),
      ]);
    });

    test('the bracketed length of a rule moves it up or down', () {
      expectRules(r'\rule[-2pt]{1em}{10pt}x', <_Rect>[(0, -0.2, 1, 1)]);
      expectMetrics(r'\rule[-2pt]{1em}{10pt}x', heightEm: 0.8, depthEm: 0.2);
      expectRules(r'\rule[2pt]{1em}{1pt}x', <_Rect>[(0, 0.2, 1, 0.1)]);
      expectMetrics(r'\rule[2pt]{1em}{1pt}', heightEm: 0.3, depthEm: 0);
    });

    test('a negative length draws back over what is before it', () {
      expectRules(r'\rule{-1em}{2pt}x', <_Rect>[(-1, 0, 1, 0.2)]);
      expectGlyphs(r'\rule{-1em}{2pt}x', <_Placed>[('𝑥', -1, 0)]);
      expectRules(r'\rule[2pt]{1em}{-1pt}x', <_Rect>[(0, 0.1, 1, 0.1)]);
    });

    test('a rule follows the size, style and colour around it', () {
      expectRules(r'\Large\rule{1em}{1em}', <_Rect>[(0, 0, 1.2, 1.2)]);
      expectRules(r'x^{\rule{1em}{1em}}', <_Rect>[(0.572, 0.363, 0.7, 0.7)]);
      final RuleItem rule = rulesOf(
        render(r'{\color{red}\rule{1em}{1em}}'),
      ).single;
      expect(rule.customColor, 0xFFFF0000);
    });

    test('a rule stands in text', () {
      expectRules(r'\text{\rule[-1pt]{1em}{2pt}a}', <_Rect>[(0, -0.1, 1, 0.2)]);
      expectRules(r'\text{\rule1em2pt a}', <_Rect>[(0, 0, 1, 0.2)]);
      expectGlyphs(r'\text{\rule1em2pt a}', <_Placed>[('a', 1, 0)]);
    });

    test('raise and lower move the next box off the baseline', () {
      expectGlyphs(r'\rule{1em}{0pt}\raise2pt{x}\lower2pt{y}', <_Placed>[
        ('𝑥', 1.0, 0.2),
        ('𝑦', 1.572, -0.2),
      ]);
      expectMetrics(r'\raise2pt{x}', heightEm: 0.642, depthEm: 0);
      expectMetrics(r'\lower2pt{y}', heightEm: 0.242, depthEm: 0.405);
      expectGlyphs(r'\raise-2pt{y}', <_Placed>[('𝑦', 0, -0.2)]);
      expectGlyphs(r'\lower-2pt{y}', <_Placed>[('𝑦', 0, 0.2)]);
      expectGlyphs(r'\raise 2pt x y', <_Placed>[
        ('𝑥', 0, 0.2),
        ('𝑦', 0.572, 0),
      ]);
      expectGlyphs(r'\raise{2pt}\hbox{x}y', <_Placed>[
        ('x', 0, 0.2),
        ('𝑦', 0.528, 0),
      ]);
      expectGlyphs(r'\raise2pt\raise2pt x', <_Placed>[('𝑥', 0, 0.4)]);
    });

    test('refuses a tower of raised boxes', () {
      for (final String tex in <String>[
        '${r'\raise1pt' * 5000}x',
        '${r'\lower1pt' * 5000}x',
        '\\newcommand\\r{\\raise1pt}${r'\r' * 5000} x',
      ]) {
        expect(
          () => engine.render(tex),
          throwsA(
            isA<TexMathBudgetError>().having(
              (TexMathBudgetError e) => e.budgetName,
              'budgetName',
              'maxNestingDepth',
            ),
          ),
        );
      }
    });

    test('a raised operator keeps its spacing and a group does not', () {
      expectGlyphs(r'a\raise1em+b', <_Placed>[
        ('𝑎', 0, 0),
        ('+', 0.751, 1),
        ('𝑏', 1.751, 0),
      ]);
      expectGlyphs(r'a\raise1em{+}b', <_Placed>[
        ('𝑎', 0, 0),
        ('+', 0.529, 1),
        ('𝑏', 1.307, 0),
      ]);
    });

    test('scripts stand where they would beside an unraised box', () {
      GlyphItem glyph(String tex, String character) => render(tex).items
          .whereType<GlyphItem>()
          .singleWhere((GlyphItem g) => g.codePoint == character.runes.single);

      for (final String script in <String>['^2', '_2']) {
        for (final String base in <String>['x', r'\frac{a}{b}', r'\hbox{b}']) {
          final GlyphItem plain = glyph('{$base}$script', '2');
          final GlyphItem raised = glyph('\\raise1em{$base}$script', '2');
          expect(raised.xEm, closeTo(plain.xEm, 1e-9));
          expect(raised.yEm, closeTo(plain.yEm, 1e-9));
        }
      }
      expect(glyph(r'\raise1em{x}^2', '𝑥').yEm, closeTo(1, 1e-9));
      // In `\vcenter` only a single character is measured as if it had not
      // moved.
      expect(
        glyph(r'\vcenter{b}^2', '2').yEm,
        closeTo(glyph('b^2', '2').yEm, 1e-9),
      );
      expect(
        glyph(r'\vcenter{\frac{a}{b}}^2', '2').yEm,
        isNot(closeTo(glyph(r'{\frac{a}{b}}^2', '2').yEm, 0.01)),
      );
    });

    test('vcenter centres its content on the axis', () {
      expectGlyphs(r'a\vcenter{x}b', <_Placed>[
        ('𝑎', 0, 0),
        ('𝑥', 0.529, 0.0345),
        ('𝑏', 1.101, 0),
      ]);
      expectGlyphs(r'a\vcenter{+}b', <_Placed>[
        ('𝑎', 0, 0),
        ('+', 0.529, 0),
        ('𝑏', 1.307, 0),
      ]);
      final DisplayMetrics plain = render(r'\frac{a}{\frac{b}{c}}').metrics;
      final DisplayMetrics centred = render(
        r'\vcenter{\frac{a}{\frac{b}{c}}}',
      ).metrics;
      expect(plain.heightEm - 0.25, isNot(closeTo(plain.depthEm + 0.25, 0.05)));
      expect(centred.heightEm - 0.25, closeTo(centred.depthEm + 0.25, 1e-9));
      expect(centred.totalHeightEm, closeTo(plain.totalHeightEm, 1e-9));
    });

    test('a strut has height and depth and nothing else', () {
      final DisplayList strut = render(r'x\strut');
      expect(strut.items.whereType<RuleItem>(), isEmpty);
      expectGlyphs(r'x\strut y', <_Placed>[('𝑥', 0, 0), ('𝑦', 0.572, 0)]);
      expectMetrics(r'x\strut', widthEm: 0.572, heightEm: 0.86, depthEm: 0.3);
      expectMetrics(r'\Large x\strut', heightEm: 1.032, depthEm: 0.36);
      expectMetrics(r'\mathstrut', widthEm: 0, heightEm: 0.748, depthEm: 0.248);
    });

    test('a missing length or box is refused', () {
      for (final String tex in <String>[
        r'\rule',
        r'\rule{1em}',
        r'\rule{1em}{x}',
        r'\rule{16px}{1bp}',
        r'\raise{x}',
        r'\raise1zz{x}',
        r'\raise 2pt',
        r'{\raise2pt}',
        r'\vcenter',
        r'\text{\rule{1em}}',
      ]) {
        expectRefused(tex, TexMathErrorClass.missingArgument);
      }
      for (final String tex in <String>[
        r'\text{\strut a}',
        r'\text{\raise2pt{x}}',
        r'\hbox{\vcenter{x}}',
      ]) {
        expect(() => render(tex), throwsA(isA<TexMathSyntaxError>()));
      }
    });

    test('exports keep the content and the lengths', () {
      expect(engine.toSpokenText(r'\raise2pt{x}\strut\rule{1em}{2pt}'), 'x');
      final String mathMl = engine.toMathMl(
        r'\rule[-1pt]{1em}{2pt}\raise2pt{x}\lower2pt{y}\strut',
      );
      expect(
        mathMl,
        contains(
          '<mpadded height="-0.1em" depth="+0.1em" voffset="-0.1em">'
          '<mspace width="1em" height="0.2em" mathbackground="currentColor"/>'
          '</mpadded>',
        ),
      );
      expect(
        mathMl,
        contains('<mpadded height="+0.2em" depth="-0.2em" voffset="0.2em">'),
      );
      expect(
        mathMl,
        contains('<mpadded height="-0.2em" depth="+0.2em" voffset="-0.2em">'),
      );
      expect(
        mathMl,
        contains('<mspace width="0em" height="0.86em" depth="0.3em"/>'),
      );
    });
  });

  group('Extension names in require', () {
    const TexMathOptions bare = TexMathOptions(
      packages: <String>['base', 'require'],
    );
    const String diagram = r'\begin{CD}A@>>>B\end{CD}';

    test('AMScd loads the commutative diagram package', () {
      final DisplayList lower = engine
          .render('\\require{amscd}$diagram', options: bare)
          .displayList;
      expect(lower.items.whereType<GlyphItem>().length, greaterThan(2));
      for (final String name in <String>['AMScd', 'amsCd']) {
        final DisplayList list = engine
            .render('\\require{$name}$diagram', options: bare)
            .displayList;
        expect(
          list.items.whereType<GlyphItem>().map(
            (GlyphItem g) => (g.codePoint, g.xEm, g.yEm),
          ),
          lower.items.whereType<GlyphItem>().map(
            (GlyphItem g) => (g.codePoint, g.xEm, g.yEm),
          ),
        );
      }
    });

    test('the allow-list holds for every spelling', () {
      expect(
        () => engine.render(
          '\\require{AMScd}$diagram',
          options: const TexMathOptions(
            packages: <String>['base', 'require'],
            requireAllowlist: <String>['cancel'],
          ),
        ),
        throwsA(isA<TexMathSyntaxError>()),
      );
    });

    test('another unknown name is refused', () {
      expect(
        () => engine.render(r'\require{tikz-cd}x', options: bare),
        throwsA(isA<TexMathSyntaxError>()),
      );
      expect(
        () => engine.render(r'\require{nosuch}x', options: bare),
        throwsA(isA<TexMathSyntaxError>()),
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
