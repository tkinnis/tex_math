import 'dart:io';

import 'package:test/test.dart';
import 'package:tex_math/tex_math.dart';

/// Agreement with the pinned MathJax oracle, in ems.
const double _toleranceEm = 0.02;

/// Length of a dash in a dashed table line, and of the gap after it, in ems.
const double _dashEm = 0.14;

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
