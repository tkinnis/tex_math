import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:tex_math/tex_math.dart';

import 'corpus.dart';

/// Repository-relative path to the bundled default OpenType math font.
const String defaultMathFontPath =
    'packages/tex_math_flutter/assets/fonts/NewCMMath-Regular.otf';

TexMathEngine? _cachedDefaultEngine;

/// Reads the raw SFNT bytes for the bundled `NewCMMath-Regular.otf` font.
Uint8List loadDefaultMathFontBytes() {
  final File fontFile = File(defaultMathFontPath);
  if (!fontFile.existsSync()) {
    throw StateError('Missing default math font: $defaultMathFontPath');
  }
  return fontFile.readAsBytesSync();
}

/// Decodes the bundled `NewCMMath-Regular.otf` font via [MathFont.fromBytes].
MathFont loadDefaultMathFont() =>
    MathFont.fromBytes(loadDefaultMathFontBytes());

/// Loads the bundled `NewCMMath-Regular.otf` font once and returns a cached
/// [TexMathEngine] configured with it.
TexMathEngine defaultVerificationEngine() {
  final TexMathEngine? cached = _cachedDefaultEngine;
  if (cached != null) {
    return cached;
  }
  final TexMathEngine engine = TexMathEngine(font: loadDefaultMathFont());
  _cachedDefaultEngine = engine;
  return engine;
}

/// Outcome of running [TexMathEngine] on a single corpus test case.
enum EngineOutcome {
  /// Accepted by both oracle and engine with matching metrics and glyphs.
  pass('pass'),

  /// Output, acceptance, or error class disagrees with expectation.
  differs('differs'),

  /// Engine deterministically threw [TexMathUnsupportedError].
  unsupported('unsupported'),

  /// Refused by both oracle and engine with compatible error classification.
  refusedMatch('refused_match'),

  /// Engine threw [TexMathBudgetError] where budget enforcement applies.
  budgetError('budget_error');

  const EngineOutcome(this.wireName);

  /// Wire identifier written into `corpus/expectations.json`.
  final String wireName;

  /// Resolves an [EngineOutcome] from its serialized wire string.
  static EngineOutcome? fromWireName(String? raw) {
    for (final EngineOutcome value in values) {
      if (value.wireName == raw) {
        return value;
      }
    }
    return null;
  }
}

/// Result of evaluating [TexMathEngine] on one [CorpusCase].
final class EngineEvaluation {
  /// Creates an engine evaluation record.
  const EngineEvaluation({
    required this.outcome,
    this.errorClass,
    this.detail,
    this.displayList,
    this.differences = const <String>[],
  });

  /// High-level evaluation outcome.
  final EngineOutcome outcome;

  /// Actual [TexMathErrorClass] `name` thrown by the engine, if any.
  final String? errorClass;

  /// Diagnostic mismatch or error message when relevant.
  final String? detail;

  /// What the engine drew, or `null` when it refused the input.
  final DisplayList? displayList;

  /// How the drawing differs from the oracle beyond font metrics, as listed by
  /// [describeDifferences].
  final List<String> differences;
}

/// Names what sets [displayList] apart from the oracle beyond the small
/// deltas of the font metrics:
///
/// * `characters`: other characters, or the same ones in another order;
/// * `rules`: another number of rules;
/// * `sizes`: a character at another size;
/// * `positions`: a character more than 0.3 em too high or low, or a character
///   or the end of the formula more than 0.3 em and 5% of the width too far
///   left or right.
///
/// The oracle draws the pieces of a stretched arrow, brace or delimiter as
/// characters or leaves them out, and the engine as glyphs without a
/// character, so such a formula can differ in `characters` alone.
List<String> describeDifferences({
  required DisplayList displayList,
  required Map<String, Object?>? oracleBox,
  required List<Object?>? oracleGlyphs,
  required List<Object?>? oracleRules,
}) {
  final double oracleWidth = (oracleBox?['width'] as num?)?.toDouble() ?? 0.0;
  final double farEm = math.max(0.3, oracleWidth * 0.05);
  final List<({int codePoint, double x, double y, double scale})> drawn =
      <({int codePoint, double x, double y, double scale})>[
        for (final GlyphItem glyph in displayList.items.whereType<GlyphItem>())
          if (_isVisible(glyph.codePoint))
            (
              codePoint: glyph.codePoint,
              x: glyph.xEm,
              y: glyph.yEm,
              scale: glyph.scaleX,
            ),
      ];
  final List<({int codePoint, double x, double y, double scale})> expected =
      <({int codePoint, double x, double y, double scale})>[
        for (final Object? raw in oracleGlyphs ?? const <Object?>[])
          if (raw case final Map<String, Object?> glyph
              when _isVisible(parseCodePoint(glyph['codePoint']) ?? 0))
            (
              codePoint: parseCodePoint(glyph['codePoint'])!,
              x: (glyph['x'] as num).toDouble(),
              y: (glyph['y'] as num).toDouble(),
              scale: (glyph['scaleX'] as num?)?.toDouble() ?? 1.0,
            ),
      ];
  bool isSame = drawn.length == expected.length;
  for (int i = 0; isSame && i < drawn.length; i++) {
    isSame = drawn[i].codePoint == expected[i].codePoint;
  }
  bool hasOtherSize = false;
  bool isFar = (displayList.metrics.widthEm - oracleWidth).abs() > farEm;
  if (isSame) {
    for (int i = 0; i < drawn.length; i++) {
      hasOtherSize |= (drawn[i].scale - expected[i].scale).abs() > 0.05;
      isFar |=
          (drawn[i].x - expected[i].x).abs() > farEm ||
          (drawn[i].y - expected[i].y).abs() > 0.3;
    }
  }
  final int ruleCount = displayList.items.whereType<RuleItem>().length;
  return <String>[
    if (!isSame) 'characters',
    if (ruleCount != (oracleRules?.length ?? 0)) 'rules',
    if (hasOtherSize) 'sizes',
    if (isFar) 'positions',
  ];
}

/// Whether a glyph of [codePoint] leaves ink that belongs to a character.
bool _isVisible(int codePoint) =>
    codePoint != 0 &&
    codePoint != 0x20 &&
    codePoint != 0xA0 &&
    codePoint != 0x2061;

/// Records [displayList] as the drawing that later runs have to repeat.
Map<String, Object?> recordDrawing(DisplayList displayList) {
  double round(double value) => (value * 1000.0).roundToDouble() / 1000.0 + 0.0;
  final DisplayMetrics metrics = displayList.metrics;
  return <String, Object?>{
    'box': <double>[
      round(metrics.widthEm),
      round(metrics.heightEm),
      round(metrics.depthEm),
    ],
    'items': <String>[
      for (final DisplayItem item in displayList.items)
        if (_recordItem(item) case (final String what, final List<double> at))
          '$what ${at.map(round).join(' ')}',
    ],
  };
}

(String, List<double>)? _recordItem(DisplayItem item) {
  String colored(String what, int? color) => color == null
      ? what
      : '$what#${color.toRadixString(16).padLeft(8, '0').toUpperCase()}';
  return switch (item) {
    GlyphItem() => (
      colored(_recordGlyph(item), item.customColor),
      <double>[item.xEm, item.yEm, item.scaleX, item.scaleY],
    ),
    RuleItem() => (
      colored(item.strokeWidthEm == null ? 'rule' : 'frame', item.customColor),
      <double>[item.xEm, item.yEm, item.widthEm, item.heightEm],
    ),
    TextItem() => (
      colored(
        'text:${item.run.text.replaceAll(' ', '\u00A0')}',
        item.customColor,
      ),
      <double>[item.xEm, item.yEm, item.widthEm, item.sizeEm],
    ),
    AnchorItem() => null,
  };
}

/// Names the character of [item], followed by the glyph when it is not the
/// character's own, as for a large operator or another design of a letter. A
/// glyph without a character has only its own number.
String _recordGlyph(GlyphItem item) {
  if (item.codePoint == 0) {
    return 'glyph:${item.glyphId}';
  }
  final String character =
      'U+${item.codePoint.toRadixString(16).toUpperCase().padLeft(4, '0')}';
  final int? own = defaultVerificationEngine().font?.glyphIdForCodePoint(
    item.codePoint,
  );
  return item.glyphId == own ? character : '$character/${item.glyphId}';
}

/// Compares [displayList] with a [recorded] drawing and describes the first
/// thing that differs by more than [toleranceEm], or returns `null`.
String? compareWithRecordedDrawing(
  DisplayList displayList,
  Map<String, Object?>? recorded, {
  required double toleranceEm,
}) {
  if (recorded == null) {
    return 'no recorded drawing';
  }
  final Map<String, Object?> live = recordDrawing(displayList);
  final List<double> liveBox = live['box']! as List<double>;
  final List<Object?> box = recorded['box'] as List<Object?>;
  for (int i = 0; i < 3; i++) {
    if ((liveBox[i] - (box[i]! as num)).abs() > toleranceEm) {
      return '${const <String>['width', 'height', 'depth'][i]} '
          '${liveBox[i]} is recorded as ${box[i]}';
    }
  }
  final List<String> liveItems = live['items']! as List<String>;
  final List<Object?> items = recorded['items'] as List<Object?>;
  if (liveItems.length != items.length) {
    return '${liveItems.length} items are recorded as ${items.length}';
  }
  for (int i = 0; i < items.length; i++) {
    final List<String> a = liveItems[i].split(' ');
    final List<String> b = (items[i]! as String).split(' ');
    bool agrees = a.first == b.first && a.length == b.length;
    for (int k = 1; agrees && k < a.length; k++) {
      agrees = (double.parse(a[k]) - double.parse(b[k])).abs() <= toleranceEm;
    }
    if (!agrees) {
      return 'item $i "${liveItems[i]}" is recorded as "${items[i]}"';
    }
  }
  return null;
}

/// Evaluates [TexMathEngine] against a corpus case and its oracle reference.
EngineEvaluation evaluateEngineAgainstOracle({
  required CorpusCase corpusCase,
  required bool oracleAccepted,
  String? oracleErrorClass,
  Map<String, Object?>? oracleBox,
  List<Object?>? oracleGlyphs,
  List<Object?>? oracleRules,
  double toleranceEm = 0.02,
  TexMathEngine? engine,
}) {
  final TexMathEngine resolvedEngine = engine ?? defaultVerificationEngine();
  final TexMathOptions options = TexMathOptions(
    displayMode: corpusCase.display
        ? TexMathDisplayMode.display
        : TexMathDisplayMode.inline,
    packages: corpusCase.packages ?? TexMathOptions.defaultPackages,
  );

  try {
    final RenderResult result = resolvedEngine.render(
      corpusCase.tex,
      options: options,
    );
    if (!oracleAccepted) {
      return EngineEvaluation(
        outcome: EngineOutcome.differs,
        detail:
            'Engine accepted input that oracle refused '
            '(${oracleErrorClass ?? 'unknown'}).',
      );
    }
    final String? mismatch = _compareDisplayList(
      displayList: result.displayList,
      oracleBox: oracleBox,
      oracleGlyphs: oracleGlyphs,
      oracleRules: oracleRules,
      toleranceEm: toleranceEm,
    );
    if (mismatch != null) {
      return EngineEvaluation(
        outcome: EngineOutcome.differs,
        detail: mismatch,
        displayList: result.displayList,
        differences: describeDifferences(
          displayList: result.displayList,
          oracleBox: oracleBox,
          oracleGlyphs: oracleGlyphs,
          oracleRules: oracleRules,
        ),
      );
    }
    return EngineEvaluation(
      outcome: EngineOutcome.pass,
      displayList: result.displayList,
    );
  } on TexMathUnsupportedError catch (err) {
    return EngineEvaluation(
      outcome: EngineOutcome.unsupported,
      errorClass: err.errorClass.name,
      detail: err.message,
    );
  } on TexMathBudgetError catch (err) {
    if (!oracleAccepted &&
        _errorClassesCompatible(err.errorClass.name, oracleErrorClass)) {
      return EngineEvaluation(
        outcome: EngineOutcome.refusedMatch,
        errorClass: err.errorClass.name,
        detail: err.message,
      );
    }
    return EngineEvaluation(
      outcome: EngineOutcome.budgetError,
      errorClass: err.errorClass.name,
      detail: err.message,
    );
  } on TexMathError catch (err) {
    if (!oracleAccepted &&
        _errorClassesCompatible(err.errorClass.name, oracleErrorClass)) {
      return EngineEvaluation(
        outcome: EngineOutcome.refusedMatch,
        errorClass: err.errorClass.name,
        detail: err.message,
      );
    }
    return EngineEvaluation(
      outcome: EngineOutcome.differs,
      errorClass: err.errorClass.name,
      detail: oracleAccepted
          ? 'Engine rejected valid input with ${err.errorClass.name}: ${err.message}'
          : 'Error class mismatch: engine=${err.errorClass.name}, '
                'oracle=${oracleErrorClass ?? 'unspecified'}',
    );
  }
}

bool _errorClassesCompatible(String actual, String? expected) {
  if (expected == null || expected.isEmpty) {
    return true;
  }
  return actual.toLowerCase() == expected.toLowerCase();
}

String? _compareDisplayList({
  required DisplayList displayList,
  required Map<String, Object?>? oracleBox,
  required List<Object?>? oracleGlyphs,
  required List<Object?>? oracleRules,
  required double toleranceEm,
}) {
  if (oracleBox != null) {
    final double expectedWidth = (oracleBox['width'] as num).toDouble();
    final double expectedHeight = (oracleBox['height'] as num).toDouble();
    final double expectedDepth = (oracleBox['depth'] as num).toDouble();

    final DisplayMetrics m = displayList.metrics;
    if ((m.widthEm - expectedWidth).abs() > toleranceEm) {
      return 'widthEm mismatch: engine=${m.widthEm}, oracle=$expectedWidth';
    }
    if ((m.heightEm - expectedHeight).abs() > toleranceEm) {
      return 'heightEm mismatch: engine=${m.heightEm}, oracle=$expectedHeight';
    }
    if ((m.depthEm - expectedDepth).abs() > toleranceEm) {
      return 'depthEm mismatch: engine=${m.depthEm}, oracle=$expectedDepth';
    }
  }

  final List<GlyphItem> actualGlyphs = displayList.items
      .whereType<GlyphItem>()
      .toList();
  if (oracleGlyphs != null) {
    if (actualGlyphs.length != oracleGlyphs.length) {
      return 'Glyph count mismatch: engine=${actualGlyphs.length}, '
          'oracle=${oracleGlyphs.length}';
    }
    for (int i = 0; i < oracleGlyphs.length; i++) {
      final Map<String, Object?> og = oracleGlyphs[i] as Map<String, Object?>;
      final GlyphItem ag = actualGlyphs[i];
      final int? expectedCp = parseCodePoint(og['codePoint']);
      if (expectedCp != null && ag.codePoint != expectedCp) {
        return 'Glyph[$i] codePoint mismatch: engine=${ag.codePoint}, '
            'oracle=$expectedCp';
      }
      final double ox = (og['x'] as num).toDouble();
      final double oy = (og['y'] as num).toDouble();
      final double osx = (og['scaleX'] as num?)?.toDouble() ?? 1.0;
      final double osy = (og['scaleY'] as num?)?.toDouble() ?? 1.0;
      if ((ag.xEm - ox).abs() > toleranceEm ||
          (ag.yEm - oy).abs() > toleranceEm) {
        return 'Glyph[$i] position mismatch: engine=(${ag.xEm}, ${ag.yEm}), '
            'oracle=($ox, $oy)';
      }
      if ((ag.scaleX - osx).abs() > toleranceEm ||
          (ag.scaleY - osy).abs() > toleranceEm) {
        return 'Glyph[$i] scale mismatch: engine=(${ag.scaleX}, ${ag.scaleY}), '
            'oracle=($osx, $osy)';
      }
    }
  }

  final List<RuleItem> actualRules = displayList.items
      .whereType<RuleItem>()
      .toList();
  if (oracleRules != null) {
    if (actualRules.length != oracleRules.length) {
      return 'Rule count mismatch: engine=${actualRules.length}, '
          'oracle=${oracleRules.length}';
    }
    for (int i = 0; i < oracleRules.length; i++) {
      final Map<String, Object?> orule = oracleRules[i] as Map<String, Object?>;
      final RuleItem ar = actualRules[i];
      final double ox = (orule['x'] as num).toDouble();
      final double oy = (orule['y'] as num).toDouble();
      final double ow = (orule['width'] as num).toDouble();
      final double oh = (orule['height'] as num).toDouble();
      if ((ar.xEm - ox).abs() > toleranceEm ||
          (ar.yEm - oy).abs() > toleranceEm ||
          (ar.widthEm - ow).abs() > toleranceEm ||
          (ar.heightEm - oh).abs() > toleranceEm) {
        return 'Rule[$i] geometry mismatch';
      }
    }
  }

  return null;
}

/// Parses an integer or hexadecimal Unicode scalar value from oracle JSON.
int? parseCodePoint(Object? raw) {
  if (raw is int) {
    return raw;
  }
  if (raw is num) {
    return raw.toInt();
  }
  if (raw is String) {
    String cleaned = raw.trim();
    if (cleaned.startsWith('U+') || cleaned.startsWith('u+')) {
      cleaned = cleaned.substring(2);
    } else if (cleaned.startsWith('0x') || cleaned.startsWith('0X')) {
      cleaned = cleaned.substring(2);
    }
    final int? parsedHex = int.tryParse(cleaned, radix: 16);
    if (parsedHex != null) {
      return parsedHex;
    }
    return int.tryParse(cleaned);
  }
  return null;
}
