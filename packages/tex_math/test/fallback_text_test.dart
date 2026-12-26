import 'dart:io';

import 'package:test/test.dart';
import 'package:tex_math/tex_math.dart';

/// Agreement with the pinned MathJax oracle, in ems.
const double _toleranceEm = 0.02;

typedef _PlacedText = (String text, double xEm, double yEm, double widthEm);

void main() {
  late TexMathEngine engine;

  setUpAll(() {
    engine = TexMathEngine(
      font: MathFont.fromBytes(_locateBundledFont().readAsBytesSync()),
    );
  });

  DisplayList render(String tex, {TexMathTextMeasurer? measureText}) =>
      engine.render(tex, measureText: measureText).displayList;

  List<TextItem> textsOf(DisplayList list) =>
      list.items.whereType<TextItem>().toList();

  GlyphItem glyph(DisplayList list, String character) => list.items
      .whereType<GlyphItem>()
      .singleWhere((GlyphItem g) => g.codePoint == character.runes.single);

  void expectTexts(DisplayList list, List<_PlacedText> expected) {
    final List<TextItem> texts = textsOf(list);
    expect(
      texts.map((TextItem t) => t.run.text).toList(),
      expected.map((_PlacedText p) => p.$1).toList(),
    );
    for (int i = 0; i < expected.length; i++) {
      final (String text, double xEm, double yEm, double widthEm) = expected[i];
      expect(texts[i].xEm, closeTo(xEm, _toleranceEm), reason: 'x of $text');
      expect(texts[i].yEm, closeTo(yEm, _toleranceEm), reason: 'y of $text');
      expect(
        texts[i].widthEm,
        closeTo(widthEm, _toleranceEm),
        reason: 'width of $text',
      );
    }
    expect(
      list.items.whereType<GlyphItem>().where(
        (GlyphItem g) => g.glyphId == 0 && g.codePoint != 0x2061,
      ),
      isEmpty,
      reason: 'characters drawn as a missing glyph',
    );
  }

  group('Text without glyphs in the math font', () {
    test('a run takes its own width before what follows', () {
      final DisplayList list = render(r'\text{损失函数}x');
      expectTexts(list, <_PlacedText>[('损失函数', 0, 0, 4)]);
      expect(glyph(list, '𝑥').xEm, closeTo(4, _toleranceEm));
      expect(list.metrics.widthEm, closeTo(4.572, _toleranceEm));
      expect(list.metrics.heightEm, closeTo(0.75, 1e-9));
      expect(list.metrics.depthEm, closeTo(0.2, 1e-9));
    });

    test('letters and spaces of the math font stand between runs', () {
      final DisplayList mixed = render(r'\text{a损b}');
      expectTexts(mixed, <_PlacedText>[('损', 0.5, 0, 1)]);
      expect(glyph(mixed, 'a').xEm, closeTo(0, _toleranceEm));
      expect(glyph(mixed, 'b').xEm, closeTo(1.5, _toleranceEm));
      expectTexts(render(r'\text{损失 函数}'), <_PlacedText>[
        ('损失', 0, 0, 2),
        ('函数', 2.332, 0, 2),
      ]);
    });

    test('it stands in mathematics, scripts and operator names', () {
      final DisplayList math = render('损+x_损');
      expectTexts(math, <_PlacedText>[
        ('损', 0, 0, 1),
        ('损', textsOf(math).last.xEm, textsOf(math).last.yEm, 0.7),
      ]);
      expect(textsOf(math).last.xEm, greaterThan(glyph(math, '𝑥').xEm + 0.5));
      expect(textsOf(math).last.yEm, lessThan(-0.1));
      expect(textsOf(math).last.sizeEm, closeTo(0.7, 1e-9));
      final DisplayList operator = render(r'\operatorname{损失}x');
      expectTexts(operator, <_PlacedText>[('损', 0, 0, 1), ('失', 1, 0, 1)]);
      expect(glyph(operator, '𝑥').xEm, closeTo(2.167, _toleranceEm));
    });

    test('a box of text leaves the size of its script', () {
      final DisplayList list = render(r'x_{\mbox{训练}}');
      expect(textsOf(list).single.sizeEm, closeTo(1.0, 1e-9));
      expect(textsOf(list).single.widthEm, closeTo(2.0, 1e-9));
      expect(
        textsOf(render(r'x_{\text{训练}}')).single.sizeEm,
        closeTo(0.7, 1e-9),
      );
      List<double> scales(String tex) => render(
        tex,
      ).items.whereType<GlyphItem>().map((GlyphItem g) => g.scaleX).toList();
      expect(scales(r'x_{\mbox{a$y_z$}}'), <double>[1.0, 1.0, 1.0, 0.7]);
      expect(scales(r'x_{\hbox{a}}'), <double>[1.0, 1.0]);
      expect(scales(r'x_{\text{a}}'), <double>[1.0, 0.7]);
      // Mathematics in it is set in text style.
      expect(scales(r'\mbox{$\frac12$}'), <double>[0.7, 0.7]);
      expect(
        engine.toMathMl(r'x_{\mbox{a}}'),
        contains('<mstyle displaystyle="false" scriptlevel="0"><mtext>a'),
      );
    });

    test('type style, size and colour carry over', () {
      TexMathTextRun runOf(String tex) => textsOf(render(tex)).single.run;
      expect(runOf(r'\textbf{损}'), const TexMathTextRun('损', isBold: true));
      expect(runOf(r'\textit{损}'), const TexMathTextRun('损', isItalic: true));
      expect(runOf(r'\mathbf{损}'), const TexMathTextRun('损'));
      final TextItem item = textsOf(
        render(r'\Large\color{red}\text{损}'),
      ).single;
      expect(item.customColor, 0xFFFF0000);
      expect(item.sizeEm, closeTo(1.2, 1e-9));
      expect(item.widthEm, closeTo(1.2, 1e-9));
    });

    test('marks and joiners stay with their character', () {
      expectTexts(render('\\text{損\uFE00\u0301x}'), <_PlacedText>[
        ('損\uFE00\u0301', 0, 0, 1),
      ]);
      expect(
        render('\\text{a\u200Db}').metrics.widthEm,
        closeTo(render(r'\text{ab}').metrics.widthEm, 1e-9),
      );
    });

    test('right-to-left words are one run and others are not', () {
      expect(
        textsOf(render(r'\text{مرحبا بالعالم}')).single.run.text,
        'مرحبا بالعالم',
      );
      expect(textsOf(render(r'\text{สวัสดี ครับ}')), hasLength(2));
      final DisplayList mixed = render(r'\text{مرحبا x}');
      expect(textsOf(mixed).single.run.text, 'مرحبا');
      expect(
        glyph(mixed, 'x').xEm,
        greaterThan(textsOf(mixed).single.widthEm + 0.3),
      );
    });

    test('a measured width replaces the estimate', () {
      final List<TexMathTextRun> asked = <TexMathTextRun>[];
      final DisplayList list = render(
        r'\text{สวัสดี}x',
        measureText: (TexMathTextRun run) {
          asked.add(run);
          return 2.5;
        },
      );
      expect(asked, <TexMathTextRun>[const TexMathTextRun('สวัสดี')]);
      expectTexts(list, <_PlacedText>[('สวัสดี', 0, 0, 2.5)]);
      expect(glyph(list, '𝑥').xEm, closeTo(2.5, 1e-9));
      for (final double? unusable in <double?>[null, double.nan, -1]) {
        expect(
          textsOf(render('损', measureText: (_) => unusable)).single.widthEm,
          1,
        );
      }
    });

    test('SVG writes text that fills the width reserved for it', () {
      final String svg = engine.renderToSvg(r'\textbf{损<失}x', fontSize: 10);
      expect(
        svg,
        contains(
          'font-family="serif" font-size="10" font-weight="bold" '
          'textLength="10" lengthAdjust="spacingAndGlyphs"',
        ),
      );
      expect(svg, contains('>损</text>'));
      expect(svg, contains('>失</text>'));
      expect(
        engine.renderToSvg(r'\text{ก&}'.replaceAll('&', r'\&')),
        contains('>ก</text>'),
      );
    });

    test('SVG escapes the text it writes', () {
      const DisplayList list = DisplayList(
        metrics: DisplayMetrics(widthEm: 2, heightEm: 1, depthEm: 0),
        items: <DisplayItem>[
          TextItem(run: TexMathTextRun('a<&b'), xEm: 0, yEm: 0, widthEm: 2),
        ],
      );
      expect(list.toSvg(), contains('>a&lt;&amp;b</text>'));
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
