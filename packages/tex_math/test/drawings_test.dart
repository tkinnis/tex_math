import 'dart:io';

import 'package:test/test.dart';
import 'package:tex_math/tex_math.dart';

/// Largest distance from a drawing written down below, in ems.
const double _toleranceEm = 0.005;

/// Something drawn, with its position and then its horizontal and vertical
/// scale, the width and height of a rule, or the width and size of a text.
///
/// A glyph is named by its character, followed by `#` and its number in the
/// font when it is not the character's own glyph, and by the number alone when
/// it is a piece of a stretched arrow. The invisible sign between a function and
/// its argument, U+2061, has glyph 0. A frame is a rule that is not filled. A
/// colour of its own follows the name of anything drawn.
typedef _Item = (String what, double xEm, double yEm, double a, double b);

typedef _Drawing = ({(double, double, double) size, List<_Item> items});

/// Holds every glyph, rule and text of the formulas in `corpus/drawings`.
///
/// `corpus/expectations.json` records drawings too, but the command that takes
/// new expectations from the oracle rewrites it. The ones here change by hand
/// only.
void main() {
  late MathFont font;
  late TexMathEngine engine;

  setUpAll(() {
    font = MathFont.fromBytes(_locate(_fontPath).readAsBytesSync());
    engine = TexMathEngine(font: font);
  });

  String colored(String what, int? color) =>
      color == null ? what : '$what ${color.toRadixString(16)}';

  _Item describe(DisplayItem item) {
    switch (item) {
      case GlyphItem():
        final bool isOwn =
            item.glyphId == font.glyphIdForCodePoint(item.codePoint);
        final String character = item.codePoint == 0
            ? ''
            : String.fromCharCode(item.codePoint);
        return (
          colored(
            isOwn ? character : '$character#${item.glyphId}',
            item.customColor,
          ),
          item.xEm,
          item.yEm,
          item.scaleX,
          item.scaleY,
        );
      case RuleItem():
        return (
          colored(
            item.strokeWidthEm == null ? 'rule' : 'frame',
            item.customColor,
          ),
          item.xEm,
          item.yEm,
          item.widthEm,
          item.heightEm,
        );
      case TextItem():
        return (
          colored('text ${item.run.text}', item.customColor),
          item.xEm,
          item.yEm,
          item.widthEm,
          item.sizeEm,
        );
      case AnchorItem():
        return ('anchor ${item.id}', item.xEm, item.yEm, 0, 0);
    }
  }

  Matcher near(double value) => closeTo(value, _toleranceEm);

  for (final MapEntry<String, _Drawing> entry in _drawings.entries) {
    test('draws ${entry.key}', () {
      final String tex = _locate(
        'corpus/drawings/${entry.key}.tex',
      ).readAsLinesSync().where((String l) => !l.startsWith('%')).join('\n');
      final DisplayList drawn = engine.render(tex).displayList;
      final List<_Item> items = drawn.items.map(describe).toList();
      final _Drawing expected = entry.value;
      expect(
        items.map((_Item i) => i.$1).toList(),
        expected.items.map((_Item i) => i.$1).toList(),
        reason: tex,
      );
      for (int i = 0; i < items.length; i++) {
        final (String what, double x, double y, double a, double b) =
            expected.items[i];
        expect(
          <double>[items[i].$2, items[i].$3, items[i].$4, items[i].$5],
          <Matcher>[near(x), near(y), near(a), near(b)],
          reason: '"$what" at $i in $tex',
        );
      }
      final DisplayMetrics metrics = drawn.metrics;
      expect(
        <double>[metrics.widthEm, metrics.heightEm, metrics.depthEm],
        <Matcher>[
          near(expected.size.$1),
          near(expected.size.$2),
          near(expected.size.$3),
        ],
        reason: 'width, height and depth of $tex',
      );
    });
  }

  test('holds each formula of the directory', () {
    final Directory directory = _locate(
      'corpus/drawings/${_drawings.keys.first}.tex',
    ).parent;
    expect(
      <String>{
        for (final File file in directory.listSync().whereType<File>())
          if (file.path.endsWith('.tex')) file.uri.pathSegments.last,
      },
      <String>{for (final String name in _drawings.keys) '$name.tex'},
    );
  });
}

const String _fontPath =
    'packages/tex_math_flutter/assets/fonts/NewCMMath-Regular.otf';

/// Finds [path] from the directory of the package or of the repository.
File _locate(String path) => <File>[
  File(path),
  File('../../$path'),
].firstWhere((File file) => file.existsSync());

const Map<String, _Drawing> _drawings = <String, _Drawing>{
  // \ce{N2 + 3H2 <=> 2NH3}
  'arrow_equilibrium': (
    size: (8.813, 0.716, 0.262),
    items: <_Item>[
      ('N', 0, 0, 1, 1),
      ('2', 0.75, -0.247, 0.7, 0.7),
      ('+', 1.378, 0, 1, 1),
      ('3', 2.378, 0, 1, 1),
      ('H', 3.045, 0, 1, 1),
      ('2', 3.795, -0.247, 0.7, 0.7),
      ('⇌#6350', 4.479, 0, 1, 1),
      ('2', 6.241, 0, 1, 1),
      ('N', 6.907, 0, 1, 1),
      ('H', 7.657, 0, 1, 1),
      ('3', 8.407, -0.247, 0.7, 0.7),
    ],
  ),
  // \ce{A ->[H+] B}
  'arrow_label_charge': (
    size: (3.517, 1.256, 0.01),
    items: <_Item>[
      ('A', 0, 0, 1, 1),
      ('#6180', 1.028, 0, 1, 1),
      ('#6181', 1.485, 0, 1, 1),
      ('#6181', 1.737, 0, 1, 1),
      ('#6182', 2.024, 0, 1, 1),
      ('H', 1.303, 0.71, 0.7, 0.7),
      ('+', 1.828, 0.964, 0.5, 0.5),
      ('B', 2.809, 0, 1, 1),
    ],
  ),
  // \ce{A ->[H2O] B}
  'arrow_label_formula': (
    size: (3.922, 1.384, 0.01),
    items: <_Item>[
      ('A', 0, 0, 1, 1),
      ('#6180', 1.028, 0, 1, 1),
      ('#6181', 1.509, 0, 1, 1),
      ('#6181', 1.814, 0, 1, 1),
      ('#6181', 2.118, 0, 1, 1),
      ('#6182', 2.43, 0, 1, 1),
      ('H', 1.303, 0.883, 0.7, 0.7),
      ('2', 1.828, 0.71, 0.5, 0.5),
      ('O', 2.117, 0.883, 0.7, 0.7),
      ('B', 3.214, 0, 1, 1),
    ],
  ),
  // \ce{Cr2O3 ->T[$\Delta$] KCr(SO4)2*12H2O}
  'arrow_label_text_hydrate': (
    size: (13.251, 1.211, 0.262),
    items: <_Item>[
      ('C', 0, 0, 1, 1),
      ('r', 0.722, 0, 1, 1),
      ('2', 1.114, -0.247, 0.7, 0.7),
      ('O', 1.52, 0, 1, 1),
      ('3', 2.298, -0.247, 0.7, 0.7),
      ('→#2017', 2.982, 0, 1, 1),
      ('Δ', 3.422, 0.71, 0.7, 0.7),
      ('K', 4.723, 0, 1, 1),
      ('C', 5.501, 0, 1, 1),
      ('r', 6.223, 0, 1, 1),
      ('(', 6.615, 0, 1, 1),
      ('S', 7.004, 0, 1, 1),
      ('O', 7.56, 0, 1, 1),
      ('4', 8.338, -0.247, 0.7, 0.7),
      (')', 8.744, 0, 1, 1),
      ('2', 9.133, -0.247, 0.7, 0.7),
      ('⋅', 9.705, 0, 1, 1),
      ('1', 10.15, 0, 1, 1),
      ('2', 10.65, 0, 1, 1),
      ('H', 11.317, 0, 1, 1),
      ('2', 12.067, -0.247, 0.7, 0.7),
      ('O', 12.473, 0, 1, 1),
    ],
  ),
  // \colorbox{yellow}{$z$} + 1
  'box_color_math': (
    size: (2.787, 0.742, 0.311),
    items: <_Item>[
      ('rule ffffff00', 0, -0.311, 1.065, 1.053),
      ('𝑧', 0.3, 0, 1, 1),
      ('+', 1.287, 0, 1, 1),
      ('1', 2.287, 0, 1, 1),
    ],
  ),
  // a \raise 4pt {b} \lower 4pt {c}
  'box_raise_lower': (
    size: (1.391, 1.094, 0.411),
    items: <_Item>[
      ('𝑎', 0, 0, 1, 1),
      ('𝑏', 0.529, 0.4, 1, 1),
      ('𝑐', 0.958, -0.4, 1, 1),
    ],
  ),
  // a \rule{2em}{0.5ex} b
  'box_rule': (
    size: (2.958, 0.694, 0.011),
    items: <_Item>[
      ('𝑎', 0, 0, 1, 1),
      ('rule', 0.529, 0, 2, 0.215),
      ('𝑏', 2.529, 0, 1, 1),
    ],
  ),
  // \boxed{\strut x}
  'box_strut': (
    size: (1.106, 1.127, 0.567),
    items: <_Item>[
      ('frame', 0.034, -0.534, 1.039, 1.627),
      ('𝑥', 0.267, 0, 1, 1),
    ],
  ),
  // a + \vcenter{\frac{b}{c}}
  'box_vcenter': (
    size: (2.624, 1.284, 0.784),
    items: <_Item>[
      ('𝑎', 0, 0, 1, 1),
      ('+', 0.751, 0, 1, 1),
      ('𝑏', 1.973, 0.59, 1, 1),
      ('𝑐', 1.971, -0.773, 1, 1),
      ('rule', 1.871, 0.143, 0.633, 0.04),
    ],
  ),
  // \ce{A^{n/2} + B_{(n-1)} + C^{(n)} + D_{n,m}}
  'chemistry_script_letters': (
    size: (11.986, 0.888, 0.421),
    items: <_Item>[
      ('A', 0, 0, 1, 1),
      ('n', 0.75, 0.363, 0.7, 0.7),
      ('/', 1.139, 0.363, 0.7, 0.7),
      ('2', 1.489, 0.363, 0.7, 0.7),
      ('+', 2.117, 0, 1, 1),
      ('B', 3.118, 0, 1, 1),
      ('(', 3.826, -0.247, 0.7, 0.7),
      ('𝑛', 4.098, -0.247, 0.7, 0.7),
      ('−', 4.518, -0.247, 0.7, 0.7),
      ('1', 5.063, -0.247, 0.7, 0.7),
      (')', 5.413, -0.247, 0.7, 0.7),
      ('+', 5.963, 0, 1, 1),
      ('C', 6.963, 0, 1, 1),
      ('(', 7.685, 0.363, 0.7, 0.7),
      ('n', 7.958, 0.363, 0.7, 0.7),
      (')', 8.347, 0.363, 0.7, 0.7),
      ('+', 8.897, 0, 1, 1),
      ('D', 9.898, 0, 1, 1),
      ('𝑛', 10.662, -0.247, 0.7, 0.7),
      (',', 11.082, -0.247, 0.7, 0.7),
      ('𝑚', 11.315, -0.247, 0.7, 0.7),
    ],
  ),
  // \require{AMScd} \begin{CD} A @>f>> B \\ @VgVV @VVhV \\ C @>>k> D \end{CD}
  'diagram_require_amscd': (
    size: (6.136, 3.184, 2.684),
    items: <_Item>[
      ('𝐴', 0.389, 1.837, 1, 1),
      ('#6180', 1.639, 1.837, 1, 1),
      ('#6181', 2.114, 1.837, 1, 1),
      ('#6181', 2.407, 1.837, 1, 1),
      ('#6181', 2.699, 1.837, 1, 1),
      ('#6181', 2.992, 1.837, 1, 1),
      ('#6181', 3.284, 1.837, 1, 1),
      ('#6181', 3.576, 1.837, 1, 1),
      ('#6182', 3.882, 1.837, 1, 1),
      ('𝑓', 2.842, 2.69, 0.7, 0.7),
      ('𝐵', 4.923, 1.837, 1, 1),
      ('#6188', 0.514, -0.663, 1, 1),
      ('#6189', 0.514, -0.209, 1, 1),
      ('#6189', 0.514, 0.043, 1, 1),
      ('#6189', 0.514, 0.294, 1, 1),
      ('#6190', 0.514, 0.581, 1, 1),
      ('𝑔', 0, 0.129, 0.7, 0.7),
      ('#6188', 5.053, -0.663, 1, 1),
      ('#6189', 5.053, -0.209, 1, 1),
      ('#6189', 5.053, 0.043, 1, 1),
      ('#6189', 5.053, 0.294, 1, 1),
      ('#6190', 5.053, 0.581, 1, 1),
      ('ℎ', 5.733, -0.027, 0.7, 0.7),
      ('𝐶', 0.406, -2.013, 1, 1),
      ('#6180', 1.639, -2.013, 1, 1),
      ('#6181', 2.114, -2.013, 1, 1),
      ('#6181', 2.407, -2.013, 1, 1),
      ('#6181', 2.699, -2.013, 1, 1),
      ('#6181', 2.992, -2.013, 1, 1),
      ('#6181', 3.284, -2.013, 1, 1),
      ('#6181', 3.576, -2.013, 1, 1),
      ('#6182', 3.882, -2.013, 1, 1),
      ('𝑘', 2.832, -2.676, 0.7, 0.7),
      ('𝐷', 4.889, -2.013, 1, 1),
    ],
  ),
  // \mathscr{L} \ne \mathcal{L}
  'letters_script_calligraphic': (
    size: (2.97, 0.73, 0.23),
    items: <_Item>[
      ('ℒ#7740', 0, 0, 1, 1),
      ('≠', 1.224, 0, 1, 1),
      ('ℒ', 2.28, 0, 1, 1),
    ],
  ),
  // x_1 + \dots + x_n
  'operator_dots_between_plus': (
    size: (5.247, 0.583, 0.255),
    items: <_Item>[
      ('𝑥', 0, 0, 1, 1),
      ('1', 0.572, -0.247, 0.7, 0.7),
      ('+', 1.2, 0, 1, 1),
      ('⋯', 2.2, 0, 1, 1),
      ('+', 3.199, 0, 1, 1),
      ('𝑥', 4.199, 0, 1, 1),
      ('𝑛', 4.771, -0.247, 0.7, 0.7),
    ],
  ),
  // \mathop{\mathrm{softmax}}\limits_{i=1}^{n} z_i
  'operator_limits_mathop': (
    size: (4.379, 1.322, 0.752),
    items: <_Item>[
      ('s', 0, 0, 1, 1),
      ('o', 0.394, 0, 1, 1),
      ('f', 0.894, 0, 1, 1),
      ('t', 1.2, 0, 1, 1),
      ('m', 1.589, 0, 1, 1),
      ('a', 2.422, 0, 1, 1),
      ('x', 2.922, 0, 1, 1),
      ('𝑖', 1.157, -0.644, 0.7, 0.7),
      ('=', 1.398, -0.644, 0.7, 0.7),
      ('1', 1.943, -0.644, 0.7, 0.7),
      ('𝑛', 1.515, 0.913, 0.7, 0.7),
      ('\u2061#0', 3.45, 0, 1, 1),
      ('𝑧', 3.617, 0, 1, 1),
      ('𝑖', 4.082, -0.247, 0.7, 0.7),
    ],
  ),
  // \underset{x}{\operatorname{argmin}}\, f(x)
  'operator_limits_underset': (
    size: (5.232, 0.748, 0.914),
    items: <_Item>[
      ('a', 0, 0, 1, 1),
      ('r', 0.5, 0, 1, 1),
      ('g', 0.892, 0, 1, 1),
      ('m', 1.392, 0, 1, 1),
      ('i', 2.225, 0, 1, 1),
      ('n', 2.503, 0, 1, 1),
      ('𝑥', 1.329, -0.806, 0.7, 0.7),
      ('𝑓', 3.392, 0, 1, 1),
      ('(', 3.882, 0, 1, 1),
      ('𝑥', 4.271, 0, 1, 1),
      (')', 4.843, 0, 1, 1),
    ],
  ),
  // \operatorname{\mathbf{Cov}}(X, Y)
  'operator_name_bold': (
    size: (4.645, 0.748, 0.248),
    items: <_Item>[
      ('𝐂', 0, 0, 1, 1),
      ('𝐨', 0.831, 0, 1, 1),
      ('𝐯', 1.406, 0, 1, 1),
      ('\u2061#0', 2.013, 0, 1, 1),
      ('(', 2.013, 0, 1, 1),
      ('𝑋', 2.402, 0, 1, 1),
      (',', 3.23, 0, 1, 1),
      ('𝑌', 3.675, 0, 1, 1),
      (')', 4.256, 0, 1, 1),
    ],
  ),
  // \hat\theta = \operatorname{arg\,min}_{\theta} L(\theta)
  'operator_name_space': (
    size: (7.507, 0.947, 0.414),
    items: <_Item>[
      ('𝜃', 0, 0, 1, 1),
      ('ˆ', 0.06, 0.255, 1, 1),
      ('=', 0.747, 0, 1, 1),
      ('a', 1.803, 0, 1, 1),
      ('r', 2.303, 0, 1, 1),
      ('g', 2.695, 0, 1, 1),
      ('m', 3.361, 0, 1, 1),
      ('i', 4.194, 0, 1, 1),
      ('n', 4.472, 0, 1, 1),
      ('𝜃', 5.028, -0.406, 0.7, 0.7),
      ('\u2061#0', 5.413, 0, 1, 1),
      ('𝐿', 5.579, 0, 1, 1),
      ('(', 6.26, 0, 1, 1),
      ('𝜃', 6.649, 0, 1, 1),
      (')', 7.118, 0, 1, 1),
    ],
  ),
  // \begin{aligned} a &= b \\[6pt] c &= d \\[24pt] e &= f \end{aligned}
  'rows_extra_spacing': (
    size: (2.383, 3.55, 3.05),
    items: <_Item>[
      ('𝑎', 0, 2.8, 1, 1),
      ('=', 0.807, 2.8, 1, 1),
      ('𝑏', 1.863, 2.8, 1, 1),
      ('𝑐', 0.096, 0.9, 1, 1),
      ('=', 0.807, 0.9, 1, 1),
      ('𝑑', 1.863, 0.9, 1, 1),
      ('𝑒', 0.063, -2.8, 1, 1),
      ('=', 0.807, -2.8, 1, 1),
      ('𝑓', 1.863, -2.8, 1, 1),
    ],
  ),
  // a = b \\ c = d
  'rows_without_environment': (
    size: (2.292, 0.75, 1.45),
    items: <_Item>[
      ('𝑎', 0, 0, 1, 1),
      ('=', 0.807, 0, 1, 1),
      ('𝑏', 1.863, 0, 1, 1),
      ('𝑐', 0.002, -1.2, 1, 1),
      ('=', 0.713, -1.2, 1, 1),
      ('𝑑', 1.769, -1.2, 1, 1),
    ],
  ),
  // \begin{array}{c:c} a & b \\ \hdashline c & d \end{array}
  'table_dashed_lines': (
    size: (3.089, 1.595, 1.095),
    items: <_Item>[
      ('𝑎', 0.5, 0.72, 1, 1),
      ('𝑏', 2.115, 0.72, 1, 1),
      ('𝑐', 0.548, -0.72, 1, 1),
      ('𝑑', 2.069, -0.72, 1, 1),
      ('rule', 0, 0.23, 0.14, 0.04),
      ('rule', 0.28, 0.23, 0.14, 0.04),
      ('rule', 0.56, 0.23, 0.14, 0.04),
      ('rule', 0.84, 0.23, 0.14, 0.04),
      ('rule', 1.12, 0.23, 0.14, 0.04),
      ('rule', 1.4, 0.23, 0.14, 0.04),
      ('rule', 1.68, 0.23, 0.14, 0.04),
      ('rule', 1.96, 0.23, 0.14, 0.04),
      ('rule', 2.24, 0.23, 0.14, 0.04),
      ('rule', 2.52, 0.23, 0.14, 0.04),
      ('rule', 2.8, 0.23, 0.14, 0.04),
      ('rule', 3.08, 0.23, 0.009, 0.04),
      ('rule', 1.529, -0.97, 0.04, 0.14),
      ('rule', 1.529, -0.69, 0.04, 0.14),
      ('rule', 1.529, -0.41, 0.04, 0.14),
      ('rule', 1.529, -0.13, 0.04, 0.14),
      ('rule', 1.529, 0.15, 0.04, 0.14),
      ('rule', 1.529, 0.43, 0.04, 0.14),
      ('rule', 1.529, 0.71, 0.04, 0.14),
      ('rule', 1.529, 0.99, 0.04, 0.14),
      ('rule', 1.529, 1.27, 0.04, 0.14),
    ],
  ),
  // \text{损失函数} = -\sum_i y_i \log p_i
  'text_chinese': (
    size: (11.088, 0.95, 1.187),
    items: <_Item>[
      ('text 损失函数', 0, 0, 4, 1),
      ('=', 4.278, 0, 1, 1),
      ('−', 5.334, 0, 1, 1),
      ('∑#6872', 6.278, 0, 1, 1),
      ('𝑖', 6.879, -1.08, 0.7, 0.7),
      ('𝑦', 7.889, 0, 1, 1),
      ('𝑖', 8.379, -0.247, 0.7, 0.7),
      ('l', 8.843, 0, 1, 1),
      ('o', 9.121, 0, 1, 1),
      ('g', 9.621, 0, 1, 1),
      ('\u2061#0', 10.121, 0, 1, 1),
      ('𝑝', 10.288, 0, 1, 1),
      ('𝑖', 10.791, -0.247, 0.7, 0.7),
    ],
  ),
  // \pu{kJ//mol}
  'unit_fraction': (
    size: (1.568, 0.88, 0.353),
    items: <_Item>[
      ('k', 0.419, 0.394, 0.7, 0.7),
      ('J', 0.789, 0.394, 0.7, 0.7),
      ('m', 0.22, -0.345, 0.7, 0.7),
      ('o', 0.803, -0.345, 0.7, 0.7),
      ('l', 1.153, -0.345, 0.7, 0.7),
      ('rule', 0.12, 0.23, 1.328, 0.04),
    ],
  ),
  // \pu{1.2e3 kJ mol-1}
  'unit_powers': (
    size: (7.514, 0.829, 0.022),
    items: <_Item>[
      ('1', 0, 0, 1, 1),
      ('.', 0.5, 0, 1, 1),
      ('2', 0.778, 0, 1, 1),
      ('⋅', 1.5, 0, 1, 1),
      ('1', 2, 0, 1, 1),
      ('0', 2.5, 0, 1, 1),
      ('3', 3, 0.363, 0.7, 0.7),
      ('k', 3.738, 0, 1, 1),
      ('J', 4.266, 0, 1, 1),
      ('m', 4.947, 0, 1, 1),
      ('o', 5.78, 0, 1, 1),
      ('l', 6.28, 0, 1, 1),
      ('−', 6.563, 0.363, 0.7, 0.7),
      ('1', 7.108, 0.363, 0.7, 0.7),
    ],
  ),
};
