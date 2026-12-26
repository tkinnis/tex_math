import 'dart:io';

import 'package:test/test.dart';
import 'package:tex_math/tex_math.dart';

/// Agreement with the pinned MathJax oracle, in ems.
const double _toleranceEm = 0.02;

typedef _Placed = (String glyph, double xEm);

void main() {
  late MathFont font;
  late TexMathEngine engine;

  setUpAll(() {
    font = MathFont.fromBytes(_locateBundledFont().readAsBytesSync());
    engine = TexMathEngine(font: font);
  });

  List<GlyphItem> glyphsOf(String tex) =>
      engine.render(tex).displayList.items.whereType<GlyphItem>().toList();

  void expectRow(String tex, List<_Placed> expected) {
    final List<GlyphItem> glyphs = glyphsOf(tex);
    expect(
      glyphs.map((GlyphItem g) => String.fromCharCode(g.codePoint)).toList(),
      expected.map((_Placed p) => p.$1).toList(),
      reason: 'glyphs of $tex',
    );
    for (int i = 0; i < expected.length; i++) {
      final (String glyph, double xEm) = expected[i];
      expect(glyphs[i].glyphId, isNot(0), reason: '$tex: no glyph for $glyph');
      expect(
        glyphs[i].xEm,
        closeTo(xEm, _toleranceEm),
        reason: '$tex: x of $glyph at $i',
      );
    }
  }

  group('Dots', () {
    test('stand on the axis before an operator, on the baseline else', () {
      expectRow(r'a+\dots+b', const <_Placed>[
        ('𝑎', 0.00),
        ('+', 0.75),
        ('⋯', 1.75),
        ('+', 2.75),
        ('𝑏', 3.75),
      ]);
      expectRow(r'\left(a=\dots=b\right)', const <_Placed>[
        ('(', 0.00),
        ('𝑎', 0.39),
        ('=', 1.20),
        ('⋯', 2.25),
        ('=', 3.31),
        ('𝑏', 4.36),
        (')', 4.79),
      ]);
      expectRow(r'a,\dots,b', const <_Placed>[
        ('𝑎', 0.00),
        (',', 0.53),
        ('…', 0.97),
        (',', 1.98),
        ('𝑏', 2.42),
      ]);
      expectRow(r'1+2+\dots', const <_Placed>[
        ('1', 0.00),
        ('+', 0.72),
        ('2', 1.72),
        ('+', 2.44),
        ('…', 3.44),
      ]);
    });

    test('keep the height that a command names', () {
      expectRow(r'a+\ldots+b', const <_Placed>[
        ('𝑎', 0.00),
        ('+', 0.75),
        ('…', 1.75),
        ('+', 2.81),
        ('𝑏', 3.81),
      ]);
    });

    test('have a thin space to a letter on both sides', () {
      for (final (String command, String glyph, double after)
          in const <(String, String, double)>[
            (r'\dots', '…', 1.70),
            (r'\ldots', '…', 1.70),
            (r'\cdots', '⋯', 1.64),
            (r'\ddots', '⋱', 1.48),
          ]) {
        expectRow('a$command b', <_Placed>[
          ('𝑎', 0.00),
          (glyph, 0.70),
          ('𝑏', after),
        ]);
      }
    });
  });

  group('A colon', () {
    test('is a relation when typed and punctuation as a command', () {
      expectRow(r'a:b', const <_Placed>[
        ('𝑎', 0.00),
        (':', 0.81),
        ('𝑏', 1.36),
      ]);
      expectRow(r'a\colon b', const <_Placed>[
        ('𝑎', 0.00),
        (':', 0.53),
        ('𝑏', 0.97),
      ]);
      expectRow(r'a{:}b', const <_Placed>[
        ('𝑎', 0.00),
        (':', 0.53),
        ('𝑏', 0.81),
      ]);
    });

    test('joins the equals sign after it', () {
      expectRow(r'a:=b', const <_Placed>[
        ('𝑎', 0.00),
        (':', 0.81),
        ('=', 1.08),
        ('𝑏', 2.14),
      ]);
    });
  });

  group('Sized delimiters', () {
    test('ending in m are relations', () {
      expectRow(r'a\bigm| b', const <_Placed>[
        ('𝑎', 0.00),
        ('∣', 0.81),
        ('𝑏', 1.42),
      ]);
      expectRow(r'a\Bigm/ b', const <_Placed>[
        ('𝑎', 0.00),
        ('/', 0.81),
        ('𝑏', 1.85),
      ]);
    });

    test('without a side are ordinary, so a sign after them is binary', () {
      expectRow(r'x\big|+1', const <_Placed>[
        ('𝑥', 0.00),
        ('∣', 0.57),
        ('+', 1.13),
        ('1', 2.13),
      ]);
      expectRow(r'\bigl|+1', const <_Placed>[
        ('∣', 0.00),
        ('+', 0.33),
        ('1', 1.11),
      ]);
    });
  });

  group('Operators typed as characters', () {
    test('have the space of the command that names them', () {
      const Map<String, String> commands = <String, String>{
        '≤': r'\le',
        '≠': r'\ne',
        '→': r'\to',
        '⇒': r'\Rightarrow',
        '∈': r'\in',
        '⊂': r'\subset',
        '∥': r'\parallel',
        '≈': r'\approx',
        '±': r'\pm',
        '×': r'\times',
        '·': r'\cdot',
        '∪': r'\cup',
        '∘': r'\circ',
        '⊗': r'\otimes',
      };
      commands.forEach((String character, String command) {
        final List<GlyphItem> typed = glyphsOf('a${character}b');
        final List<GlyphItem> named = glyphsOf('a$command b');
        expect(typed, hasLength(3), reason: character);
        for (int i = 0; i < 3; i++) {
          expect(
            typed[i].xEm,
            closeTo(named[i].xEm, _toleranceEm),
            reason: '$character at $i',
          );
        }
      });
    });

    test('take the thick space of relations and the medium of binaries', () {
      expectRow('a≤b', const <_Placed>[
        ('𝑎', 0.00),
        ('≤', 0.81),
        ('𝑏', 1.86),
      ]);
      expectRow('a±b', const <_Placed>[
        ('𝑎', 0.00),
        ('±', 0.75),
        ('𝑏', 1.75),
      ]);
      expectRow('−b', const <_Placed>[('−', 0.00), ('𝑏', 0.78)]);
    });

    test('draw a sum at the size of a display, with limits on request', () {
      expectRow('a∑b', const <_Placed>[
        ('𝑎', 0.00),
        ('∑', 0.70),
        ('𝑏', 2.31),
      ]);
      final List<GlyphItem> beside = glyphsOf('∑^n');
      expect(beside[1].xEm, greaterThan(1.4));
      final List<GlyphItem> above = glyphsOf(r'∑\limits^n');
      expect(above[1].xEm, closeTo(0.51, _toleranceEm));
      expect(above[1].yEm, closeTo(1.16, _toleranceEm));
    });

    test('leave letters and signs that are no operators alone', () {
      expectRow('a∞b', const <_Placed>[
        ('𝑎', 0.00),
        ('∞', 0.53),
        ('𝑏', 1.53),
      ]);
      expectRow('⟨a⟩', const <_Placed>[('⟨', 0.00), ('𝑎', 0.39), ('⟩', 0.92)]);
    });
  });

  test('a tie and a control space are as wide as the space of the font', () {
    final double space =
        font.advanceWidthForGlyph(font.glyphIdForCodePoint(0x20)) /
        font.unitsPerEm;
    for (final String tex in <String>['a~b', r'a\ b', r'a\space b']) {
      expect(
        glyphsOf(tex)[1].xEm,
        closeTo(glyphsOf('ab')[1].xEm + space, 1e-9),
        reason: tex,
      );
    }
    expect(space, closeTo(0.332, 0.002));
  });

  group('Script alphabets', () {
    test('mathscr draws the roundhand capitals and mathcal the others', () {
      expectRow(
        r'\mathscr{L}\mathscr{A}\mathscr{H}\mathscr{B}\mathscr{F}',
        const <_Placed>[
          ('ℒ', 0.00),
          ('𝒜', 0.95),
          ('ℋ', 1.80),
          ('ℬ', 2.80),
          ('ℱ', 3.75),
        ],
      );
      expect(
        glyphsOf(r'\mathscr{L}').single.glyphId,
        font.variationGlyph(0x2112, 0xFE01),
      );
      expect(
        glyphsOf(r'\mathcal{L}').single.glyphId,
        font.glyphIdForCodePoint(0x2112),
      );
    });

    test('bold keeps the design', () {
      final int? bold = font.variationGlyph(0x1D4DB, 0xFE01);
      expect(bold, isNotNull);
      expect(glyphsOf(r'\mathbfscr{L}').single.glyphId, bold);
      expect(glyphsOf(r'\boldsymbol{\mathscr{L}}').single.glyphId, bold);
      expect(
        glyphsOf(r'\mathbfcal{L}').single.glyphId,
        font.glyphIdForCodePoint(0x1D4DB),
      );
    });

    test('a font lists only the sequences it draws in another design', () {
      expect(font.variationGlyph(0x2112, 0xFE02), isNull);
      expect(font.variationGlyph(0x41, 0xFE01), isNull);
      expect(const MathFont.stub().variationGlyph(0x2112, 0xFE01), isNull);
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
