import 'dart:math' as math;

import '../ast.dart';
import '../display_list.dart';
import '../error.dart';
import '../font.dart';
import '../options.dart';
import '../shared/colors.dart';
import '../shared/layout_constants.dart';
import '../shared/math_symbols.dart';
import '../source_span.dart';
import 'box.dart';
import 'fallback_text.dart';
import 'glyph_resolve.dart';
import 'matrix_layout.dart';
import 'stretchy.dart';
import 'style_spacing.dart';

/// Lays out a parsed [MathNode] syntax tree into a coordinate-resolved
/// [DisplayList] strictly driven by [font]'s OpenType `MATH` table.
///
/// [measureText] gives the width of text that [font] has no glyphs for.
DisplayList layoutMathTree(
  MathNode syntaxTree, {
  required MathFont font,
  required TexMathOptions options,
  String? source,
  TexMathTextMeasurer? measureText,
}) {
  final MathTableData? mathTable = font.mathTable;
  if (mathTable == null) {
    throw TexMathFontError(
      'MathFont is missing an OpenType MATH table required for layout.',
      errorClass: TexMathErrorClass.invalidFont,
      span: syntaxTree.span,
    );
  }

  final TexMathDisplayMode rootDisplayMode = syntaxTree is MathRootNode
      ? syntaxTree.displayMode
      : options.displayMode;
  final TexMathStyle initialStyle =
      rootDisplayMode == TexMathDisplayMode.display
      ? TexMathStyle.display
      : TexMathStyle.text;
  final Map<String, String> labels = syntaxTree is MathRootNode
      ? syntaxTree.labels
      : const <String, String>{};

  final _AppendixGLayoutEngine engine = _AppendixGLayoutEngine(
    font: font,
    mathTable: mathTable,
    options: options,
    labels: labels,
    measureText: measureText,
  );
  final MathBox rootBox = engine._layoutNode(
    syntaxTree,
    _LayoutState(
      style: initialStyle,
      isTopLevel: true,
      isInline: rootDisplayMode == TexMathDisplayMode.inline,
    ),
  );
  return rootBox.toDisplayList(
    unitsPerEm: font.unitsPerEm,
    source: source,
    maxOutputItems: options.budgets.maxOutputItems,
    fontSignature: font.signature,
  );
}

class _LayoutState {
  const _LayoutState({
    required this.style,
    this.fontVariant,
    this.isTextMode = false,
    this.fontScale = 1.0,
    this.isTopLevel = false,
    this.isInline = false,
    this.alignsLinesLeft = false,
  });

  final TexMathStyle style;
  final TexMathFontVariant? fontVariant;
  final bool isTextMode;
  final double fontScale;
  final bool isTopLevel;

  /// Whether the whole formula is set inline.
  final bool isInline;

  /// Whether the lines of a broken formula start together instead of being
  /// centred on one another, as inside a radical or an accent.
  final bool alignsLinesLeft;

  _LayoutState copyWith({
    TexMathStyle? style,
    TexMathFontVariant? fontVariant,
    bool clearFontVariant = false,
    bool? isTextMode,
    double? fontScale,
    bool? isTopLevel,
    bool? alignsLinesLeft,
  }) {
    return _LayoutState(
      style: style ?? this.style,
      fontVariant: clearFontVariant ? null : (fontVariant ?? this.fontVariant),
      isTextMode: isTextMode ?? this.isTextMode,
      fontScale: fontScale ?? this.fontScale,
      isTopLevel: isTopLevel ?? this.isTopLevel,
      isInline: isInline,
      alignsLinesLeft: alignsLinesLeft ?? this.alignsLinesLeft,
    );
  }

  _LayoutState nested({
    TexMathStyle? style,
    TexMathFontVariant? fontVariant,
    bool clearFontVariant = false,
    bool? isTextMode,
    double? fontScale,
    bool? alignsLinesLeft,
  }) {
    return copyWith(
      style: style,
      fontVariant: fontVariant,
      clearFontVariant: clearFontVariant,
      isTextMode: isTextMode,
      fontScale: fontScale,
      isTopLevel: false,
      alignsLinesLeft: alignsLinesLeft,
    );
  }
}

class _RowAtom {
  const _RowAtom({
    required this.box,
    required this.scriptLevel,
    required this.isTransparent,
    this.lineSpacingEm,
  });

  final MathBox box;
  final int scriptLevel;
  final bool isTransparent;

  /// Space below the line that this atom ends, or null inside a line.
  final double? lineSpacingEm;
}

/// One line of a formula broken by `\\`.
class _Line {
  const _Line({required this.box, this.spacingEm = 0.0});

  final MathBox box;

  /// Space between this line and the next.
  final double spacingEm;
}

class _AppendixGLayoutEngine {
  _AppendixGLayoutEngine({
    required this.font,
    required this.mathTable,
    required this.options,
    required this.labels,
    this.measureText,
  }) : constants = mathTable.constants,
       upem = font.unitsPerEm.toDouble();

  final MathFont font;
  final MathTableData mathTable;
  final MathConstants constants;
  final TexMathOptions options;
  final Map<String, String> labels;
  final TexMathTextMeasurer? measureText;
  final double upem;

  double _scale(_LayoutState state) =>
      scaleForStyle(state.style, constants) * state.fontScale;

  MathBox _layoutNode(
    MathNode node,
    _LayoutState state, {
    TexMathAtomClass? leadingImplicitClass,
  }) {
    switch (node) {
      case MathRootNode(:final List<MathNode> children):
        return _layoutSequence(
          children,
          state,
          span: node.span,
          leadingImplicitClass: leadingImplicitClass,
        );

      case MathGroupNode():
        return _layoutGroupNode(
          node,
          state,
          leadingImplicitClass: leadingImplicitClass,
        );

      case SymbolNode():
        return _layoutSymbolNode(node, state);

      case OperatorNode():
        return _layoutOperatorNode(node, state);

      case FractionNode():
        return _layoutFractionNode(node, state);

      case ScriptNode():
        return _layoutScriptNode(node, state);

      case RadicalNode():
        return _layoutRadicalNode(node, state);

      case AccentNode():
        return _layoutAccentNode(node, state);

      case DelimiterNode():
        return _layoutDelimiterNode(node, state);

      case MatrixNode():
        return layoutMatrixNode(
          node: node,
          font: font,
          mathTable: mathTable,
          currentStyle: state.style,
          fontScale: state.fontScale,
          multlineWidthEm: options.multlineWidthEm,
          layoutCell:
              (
                MathNode cell, {
                required TexMathStyle style,
                TexMathAtomClass? leadingImplicitClass,
              }) {
                return _layoutNode(
                  cell,
                  state.nested(style: style, alignsLinesLeft: false),
                  leadingImplicitClass: leadingImplicitClass,
                );
              },
        );

      case TextNode():
        return _layoutTextNode(node, state.nested());

      case SpaceNode():
        if (node.isLineBreak) {
          return _layoutSequence(<MathNode>[node], state, span: node.span);
        }
        return KernBox(
          widthEm: (_wordSpaceEm(node.command) ?? node.widthEm) * _scale(state),
          atomClass: TexMathAtomClass.ord,
          span: node.span,
        );

      case StyleNode():
        return _layoutSequence(
          node.children,
          _styledState(node, state),
          span: node.span,
          leadingImplicitClass: leadingImplicitClass,
        );

      case ColorNode():
        return _layoutColorNode(node, state);

      case TagNode():
        return _layoutTagNode(node, state.nested());

      case ErrorNode():
        final String display = node.rawSource.isNotEmpty
            ? node.rawSource
            : node.error.message;
        final MathBox errBox = _layoutTextNode(
          TextNode(span: node.span, text: display, styleCommand: 'texttt'),
          state.nested(isTextMode: true),
        );
        return errBox.withMetadata(
          atomClass: TexMathAtomClass.ord,
          colorRole: TexMathColorRole.error,
          inheritColor: false,
        );
    }
  }

  _LayoutState _styledState(StyleNode node, _LayoutState state) => state
      .copyWith(style: node.style, fontScale: node.scaleEm ?? state.fontScale);

  /// Which of the four arguments of `\mathchoice` is drawn in [style].
  int _mathChoiceIndex(TexMathStyle style) =>
      switch (scriptLevelForStyle(style)) {
        0 => isDisplayStyle(style) ? 0 : 1,
        1 => 2,
        _ => 3,
      };

  /// Lays out [nodes] in a row, or in one row per line when `\\` breaks them.
  ///
  /// When [linesOut] is given and the nodes hold a line break, their lines are
  /// added to it for the enclosing row to join, and the result is empty.
  MathBox _layoutSequence(
    List<MathNode> nodes,
    _LayoutState state, {
    SourceSpan? span,
    TexMathAtomClass outerClass = TexMathAtomClass.ord,
    TexMathAtomClass? leadingImplicitClass,
    bool preserveInnerBoundaryClass = false,
    List<_Line>? linesOut,
  }) {
    if (nodes.isEmpty) {
      return KernBox(widthEm: 0.0, atomClass: outerClass, span: span);
    }

    final double scale = _scale(state);
    final int curLevel = scriptLevelForStyle(state.style);
    final List<_RowAtom> rawAtoms = <_RowAtom>[];

    for (int i = 0; i < nodes.length; i++) {
      final MathNode child = nodes[i];
      _appendNodeAtoms(
        node: child,
        state: state,
        nextSibling: i + 1 < nodes.length ? nodes[i + 1] : null,
        out: rawAtoms,
        defaultLevel: curLevel,
      );
    }

    if (rawAtoms.isEmpty) {
      return KernBox(widthEm: 0.0, atomClass: outerClass, span: span);
    }

    if (rawAtoms.length == 1 &&
        !rawAtoms[0].isTransparent &&
        leadingImplicitClass == null) {
      final _RowAtom entry = rawAtoms[0];
      if (entry.box is! KernBox) {
        final TexMathAtomClass promotedClass = promoteAtomClass(
          atomClass: entry.box.atomClass,
          prevClass: null,
          nextClass: null,
        );
        final BreakPoint breakHint = state.isTopLevel
            ? _breakPointForClass(promotedClass, existing: entry.box.breakPoint)
            : BreakPoint.none;
        final TexMathAtomClass finalOuterClass = preserveInnerBoundaryClass
            ? promotedClass
            : outerClass;
        if (entry.box.atomClass == finalOuterClass &&
            entry.box.breakPoint == breakHint) {
          return entry.box;
        }
        return entry.box.withMetadata(
          atomClass: finalOuterClass,
          breakPoint: breakHint,
        );
      }
    }

    // Collect indices of non-transparent atoms for unary/binary resolution.
    final int rawCount = rawAtoms.length;
    final List<int> atomIndices = <int>[];
    final List<TexMathAtomClass> promoted = List<TexMathAtomClass>.filled(
      rawCount,
      TexMathAtomClass.ord,
    );
    for (int i = 0; i < rawCount; i++) {
      final _RowAtom raw = rawAtoms[i];
      promoted[i] = raw.box.atomClass;
      if (!raw.isTransparent) {
        atomIndices.add(i);
      }
    }

    // Resolve unary/binary `+`, `-`, `\pm`, `\mp` promotions.
    for (int k = 0; k < atomIndices.length; k++) {
      final int idx = atomIndices[k];
      final TexMathAtomClass? prevClass = k > 0
          ? promoted[atomIndices[k - 1]]
          : leadingImplicitClass;
      final TexMathAtomClass? nextClass = k + 1 < atomIndices.length
          ? rawAtoms[atomIndices[k + 1]].box.atomClass
          : null;
      promoted[idx] = promoteAtomClass(
        atomClass: promoted[idx],
        prevClass: prevClass,
        nextClass: nextClass,
      );
    }

    // Insert TeX inter-atom spacing and BreakPoint hints.
    List<MathBox> laidChildren = <MathBox>[];
    final List<_Line> lines = <_Line>[];
    int? prevAtomIdx;
    TexMathAtomClass? prevAtomClass = leadingImplicitClass;
    int prevAtomLevel = curLevel;

    for (int i = 0; i < rawAtoms.length; i++) {
      final _RowAtom entry = rawAtoms[i];
      if (entry.isTransparent) {
        laidChildren.add(entry.box);
        final double? lineSpacingEm = entry.lineSpacingEm;
        if (lineSpacingEm != null) {
          lines.add(
            _Line(
              box: HBox(children: laidChildren),
              spacingEm: lineSpacingEm,
            ),
          );
          laidChildren = <MathBox>[];
        }
        continue;
      }

      final TexMathAtomClass resolvedClass = promoted[i];
      // The first atom of a line has nothing beside it to be spaced from.
      final bool startsLine = lines.isNotEmpty && laidChildren.isEmpty;
      if (!startsLine &&
          prevAtomClass != null &&
          (prevAtomIdx != null || leadingImplicitClass != null)) {
        final double spaceEm = interAtomSpaceEm(
          left: prevAtomClass,
          right: resolvedClass,
          leftLevel: prevAtomLevel,
          rightLevel: entry.scriptLevel,
          styleScale: scale,
        );
        if (spaceEm > 0.0) {
          laidChildren.add(KernBox(widthEm: spaceEm));
        }
      }

      final BreakPoint breakHint = state.isTopLevel
          ? _breakPointForClass(resolvedClass, existing: entry.box.breakPoint)
          : BreakPoint.none;
      final MathBox updated =
          (resolvedClass != entry.box.atomClass ||
              breakHint != entry.box.breakPoint)
          ? entry.box.withMetadata(
              atomClass: resolvedClass,
              breakPoint: breakHint,
            )
          : entry.box;
      laidChildren.add(updated);

      prevAtomIdx = i;
      prevAtomClass = resolvedClass;
      prevAtomLevel = entry.scriptLevel;
    }

    if (lines.isNotEmpty) {
      lines.add(_Line(box: HBox(children: laidChildren)));
      if (linesOut != null) {
        linesOut.addAll(lines);
        return KernBox(widthEm: 0.0, atomClass: outerClass, span: span);
      }
      return _stackLines(lines, state, atomClass: outerClass, span: span);
    }

    final TexMathAtomClass finalOuterClass =
        preserveInnerBoundaryClass && atomIndices.length == 1
        ? promoted[atomIndices.first]
        : outerClass;

    if (laidChildren.length == 1 && laidChildren.first is! KernBox) {
      final MathBox single = laidChildren.first;
      return single.atomClass == finalOuterClass
          ? single
          : single.withMetadata(atomClass: finalOuterClass);
    }
    return HBox(children: laidChildren, atomClass: finalOuterClass, span: span);
  }

  /// Stacks [lines] with the baseline of the first as the baseline of all.
  MathBox _stackLines(
    List<_Line> lines,
    _LayoutState state, {
    required TexMathAtomClass atomClass,
    SourceSpan? span,
  }) {
    final double scale = _scale(state);
    final double minHeight = LayoutDefaults.lineHeightEm * scale;
    final double minDepth = LayoutDefaults.lineDepthEm * scale;
    final bool alignsLeft = state.isInline || state.alignsLinesLeft;
    double width = 0.0;
    for (final _Line line in lines) {
      width = math.max(width, line.box.widthEm);
    }

    final List<VBoxChild> placed = <VBoxChild>[];
    double height = double.negativeInfinity;
    double depth = double.negativeInfinity;
    double baseline = 0.0;
    // Inline lines are drawn without the space between them, which still
    // counts in the depth of the formula.
    double skipped = 0.0;
    for (int i = 0; i < lines.length; i++) {
      final MathBox box = lines[i].box;
      final double lineHeight = math.max(minHeight, box.heightEm);
      final double lineDepth = math.max(minDepth, box.depthEm);
      if (i > 0) {
        baseline -= lineHeight;
      }
      placed.add(
        VBoxChild(
          box: box,
          xEm: alignsLeft ? 0.0 : (width - box.widthEm) / 2.0,
          yEm: baseline + skipped,
        ),
      );
      height = math.max(height, baseline + lineHeight);
      depth = math.max(depth, lineDepth - baseline);
      final double spacing = lines[i].spacingEm;
      baseline -= lineDepth + spacing;
      if (state.isInline) {
        skipped += spacing;
      }
    }
    return VBox.positioned(
      children: placed,
      widthEm: width,
      heightEm: math.max(0.0, height),
      depthEm: math.max(0.0, depth),
      atomClass: atomClass,
      span: span,
    );
  }

  /// Raises [box], a stack of lines, so that its last line is on the baseline,
  /// as the lines under a radical are.
  MathBox _alignOnLastLine(MathBox box, double scale) {
    if (box is! VBox || box.placements.isEmpty) {
      return box;
    }
    final double lastDepth = math.max(
      LayoutDefaults.lineDepthEm * scale,
      box.placements.last.box.depthEm,
    );
    final double raise = box.depthEm - lastDepth;
    return VBox.positioned(
      children: <VBoxChild>[VBoxChild(box: box, yEm: raise)],
      widthEm: box.widthEm,
      heightEm: box.heightEm + raise,
      depthEm: lastDepth,
      atomClass: box.atomClass,
      span: box.span,
    );
  }

  /// Whether the lines of [node] join the row it stands in, so that what
  /// follows the group continues its last line.
  bool _flowsLines(MathNode node) {
    switch (node) {
      case MathGroupNode(role: null, atomClass: null):
        return _holdsLineBreak(node.children);
      case ColorNode(backgroundColor: null, borderColor: null):
        return _holdsLineBreak(node.children);
      case _:
        return false;
    }
  }

  bool _holdsLineBreak(List<MathNode> nodes) {
    for (final MathNode node in nodes) {
      final bool holds = switch (node) {
        SpaceNode(:final bool isLineBreak) => isLineBreak,
        StyleNode(:final List<MathNode> children) => _holdsLineBreak(children),
        _ => _flowsLines(node),
      };
      if (holds) {
        return true;
      }
    }
    return false;
  }

  void _appendFlowingLines({
    required MathNode node,
    required _LayoutState state,
    required List<_RowAtom> out,
    required int scriptLevel,
  }) {
    final List<_Line> lines = <_Line>[];
    switch (node) {
      case MathGroupNode(:final List<MathNode> children):
        _layoutSequence(
          children,
          state.copyWith(fontVariant: node.fontVariant, isTopLevel: false),
          linesOut: lines,
        );
      case ColorNode(:final List<MathNode> children):
        _layoutSequence(children, state, linesOut: lines);
      case _:
        break;
    }
    for (int i = 0; i < lines.length; i++) {
      final MathBox box = lines[i].box;
      out.add(
        _RowAtom(
          box: node is ColorNode ? _withForeground(node, box) : box,
          scriptLevel: scriptLevel,
          isTransparent: false,
        ),
      );
      if (i + 1 < lines.length) {
        out.add(
          _RowAtom(
            box: const KernBox(widthEm: 0.0),
            scriptLevel: scriptLevel,
            isTransparent: true,
            lineSpacingEm: lines[i].spacingEm,
          ),
        );
      }
    }
  }

  void _appendNodeAtoms({
    required MathNode node,
    required _LayoutState state,
    required MathNode? nextSibling,
    required List<_RowAtom> out,
    required int defaultLevel,
  }) {
    if (node is StyleNode) {
      final _LayoutState subState = state.copyWith(
        style: node.style,
        fontScale: node.scaleEm ?? state.fontScale,
      );
      final int subLevel = scriptLevelForStyle(subState.style);
      for (int i = 0; i < node.children.length; i++) {
        _appendNodeAtoms(
          node: node.children[i],
          state: subState,
          nextSibling: i + 1 < node.children.length
              ? node.children[i + 1]
              : nextSibling,
          out: out,
          defaultLevel: subLevel,
        );
      }
      return;
    }

    if (node is MathGroupNode &&
        node.role == null &&
        !node.isExplicitGroup &&
        node.atomClass == null) {
      final _LayoutState subState = node.fontVariant != null
          ? state.copyWith(fontVariant: node.fontVariant)
          : state;
      for (int i = 0; i < node.children.length; i++) {
        _appendNodeAtoms(
          node: node.children[i],
          state: subState,
          nextSibling: i + 1 < node.children.length
              ? node.children[i + 1]
              : nextSibling,
          out: out,
          defaultLevel: defaultLevel,
        );
      }
      return;
    }

    if (node is SpaceNode && node.isLineBreak) {
      out.add(
        _RowAtom(
          box: KernBox(
            widthEm: 0.0,
            atomClass: TexMathAtomClass.ord,
            span: node.span,
            breakPoint: state.isTopLevel
                ? const BreakPoint(
                    kind: MathBreakKind.explicit,
                    isExplicit: true,
                    isGood: true,
                  )
                : BreakPoint.none,
          ),
          scriptLevel: defaultLevel,
          isTransparent: true,
          lineSpacingEm:
              (node.lineSpacingEm ?? LayoutDefaults.lineSpacingEm) *
              _scale(state),
        ),
      );
      return;
    }

    if (_flowsLines(node)) {
      _appendFlowingLines(
        node: node,
        state: state,
        out: out,
        scriptLevel: defaultLevel,
      );
      return;
    }

    final MathBox box = _layoutNode(node, state);
    if (node is OperatorNode && node.command == 'bmod') {
      final double pad = thickMuSkipEm * _scale(state);
      out.add(
        _RowAtom(
          box: HBox(
            children: <MathBox>[
              KernBox(widthEm: pad),
              box,
              KernBox(widthEm: pad),
            ],
            atomClass: TexMathAtomClass.ord,
            span: node.span,
          ),
          scriptLevel: defaultLevel,
          isTransparent: false,
        ),
      );
      return;
    }
    final bool isTransparent =
        node is SpaceNode || (node is TagNode && node.isLabelDefinition);
    out.add(
      _RowAtom(
        box: box,
        scriptLevel: defaultLevel,
        isTransparent: isTransparent,
      ),
    );

    if (_isNamedFunctionAtom(node) && _shouldInsertApplyFunction(nextSibling)) {
      out.add(
        _RowAtom(
          box: buildApplyFunctionBox(span: node.span),
          scriptLevel: defaultLevel,
          isTransparent: true,
        ),
      );
    }
  }

  BreakPoint _breakPointForClass(
    TexMathAtomClass atomClass, {
    required BreakPoint existing,
  }) {
    if (existing != BreakPoint.none) {
      return existing;
    }
    switch (atomClass) {
      case TexMathAtomClass.bin:
        return const BreakPoint(kind: MathBreakKind.afterBinary, penalty: 700);
      case TexMathAtomClass.rel:
        return const BreakPoint(
          kind: MathBreakKind.afterRelation,
          penalty: 500,
        );
      case TexMathAtomClass.ord:
      case TexMathAtomClass.op:
      case TexMathAtomClass.open:
      case TexMathAtomClass.close:
      case TexMathAtomClass.punct:
      case TexMathAtomClass.inner:
        return BreakPoint.none;
    }
  }

  bool _isNamedFunctionAtom(MathNode node) {
    if (node is OperatorNode) {
      if (node.isLarge || node.isExtensible) {
        return false;
      }
      if (node.body == null && node.operatorName.trim().isEmpty) {
        return false;
      }
      if (node.isDeclared || node.command == 'mathop') {
        return true;
      }
      final String? cmd = node.command;
      if (cmd != null && namedLimitOperators.contains(cmd)) {
        return false;
      }
      return (cmd != null && namedFunctionOperators.contains(cmd)) ||
          namedFunctionOperators.contains(node.operatorName);
    }
    if (node is ScriptNode) {
      return node.movableLimits && _isNamedFunctionAtom(node.base);
    }
    if (node is MathGroupNode &&
        node.role == null &&
        !node.isExplicitGroup &&
        node.children.length == 1) {
      return _isNamedFunctionAtom(node.children.first);
    }
    return false;
  }

  bool _shouldInsertApplyFunction(MathNode? next) {
    if (next == null || next is SpaceNode) {
      return false;
    }
    if (next is TagNode && next.isLabelDefinition) {
      return false;
    }
    if (next is MathGroupNode && next.children.isEmpty) {
      return false;
    }
    final TexMathAtomClass? nextClass = _leadingAtomClass(next);
    if (nextClass == TexMathAtomClass.bin ||
        nextClass == TexMathAtomClass.rel ||
        nextClass == TexMathAtomClass.close ||
        nextClass == TexMathAtomClass.punct) {
      return false;
    }
    return true;
  }

  TexMathAtomClass? _leadingAtomClass(MathNode node) {
    switch (node) {
      case SymbolNode(:final TexMathAtomClass? atomClass):
        return atomClass ?? TexMathAtomClass.ord;
      case OperatorNode():
        return TexMathAtomClass.op;
      case DelimiterNode():
        return node.atomClass ??
            (node.leftDelimiter != null
                ? TexMathAtomClass.open
                : TexMathAtomClass.close);
      case MathGroupNode(:final TexMathAtomClass? atomClass):
        if (atomClass != null) {
          return atomClass;
        }
        if (node.isExplicitGroup) {
          return TexMathAtomClass.ord;
        }
        if (node.children.isNotEmpty) {
          return _leadingAtomClass(node.children.first);
        }
        return TexMathAtomClass.ord;
      case ScriptNode(:final MathNode base):
        return _leadingAtomClass(base);
      case FractionNode():
        return TexMathAtomClass.inner;
      case StyleNode(:final List<MathNode> children):
        return children.isNotEmpty ? _leadingAtomClass(children.first) : null;
      case ColorNode(:final List<MathNode> children):
        return children.isNotEmpty
            ? _leadingAtomClass(children.first)
            : TexMathAtomClass.ord;
      case MathRootNode():
      case RadicalNode():
      case AccentNode():
      case MatrixNode():
      case TextNode():
      case SpaceNode():
      case TagNode():
      case ErrorNode():
        return TexMathAtomClass.ord;
    }
  }

  /// Width of the font's space when [command] stands for the space between two
  /// words (`~` and `\ `), or null for a command with a width of its own.
  double? _wordSpaceEm(String? command) {
    if (command != '~' &&
        command != ' ' &&
        command != 'space' &&
        command != 'nobreakspace' &&
        command != '\u00A0') {
      return null;
    }
    final int glyphId = font.glyphIdForCodePoint(0x0020);
    final double widthEm = font.advanceWidthForGlyph(glyphId) / upem;
    return glyphId == 0 || widthEm <= 0 ? null : widthEm;
  }

  MathBox _layoutGroupNode(
    MathGroupNode node,
    _LayoutState state, {
    TexMathAtomClass? leadingImplicitClass,
  }) {
    final String? role = node.role;
    if (role != null) {
      final _LayoutState innerState = state.nested();
      final _LayoutState framedState = innerState.copyWith(
        alignsLinesLeft: true,
      );
      switch (role) {
        case 'boxed':
          return _layoutBoxedGroup(node, framedState);
        case 'bbox':
          return _layoutBboxGroup(node, framedState);
        case 'cancel':
        case 'bcancel':
        case 'xcancel':
        case 'cancelto':
          return _layoutCancelGroup(node, framedState, role);
        case 'enclose':
          return _layoutEncloseGroup(node, framedState);
        case 'prooftree':
        case 'prooftree_rule':
          return layoutProoftreeGroup(
            node: node,
            font: font,
            mathTable: mathTable,
            currentStyle: state.style,
            fontScale: state.fontScale,
            layoutCell:
                (
                  MathNode cell, {
                  required TexMathStyle style,
                  TexMathAtomClass? leadingImplicitClass,
                }) {
                  return _layoutNode(
                    cell,
                    innerState.copyWith(style: style),
                    leadingImplicitClass: leadingImplicitClass,
                  );
                },
          );
        case 'numcases':
        case 'subnumcases':
          return _layoutSequence(
            node.children,
            innerState,
            span: node.span,
            outerClass: node.atomClass ?? TexMathAtomClass.ord,
            preserveInnerBoundaryClass: true,
          );
        case 'smash':
        case 'smash_t':
        case 'smash_b':
        case 'smash_tb':
          final MathBox inner = _layoutSequence(
            node.children,
            innerState,
            span: node.span,
            outerClass: node.atomClass ?? TexMathAtomClass.ord,
          );
          final bool smashTop = role != 'smash_b';
          final bool smashBottom = role != 'smash_t';
          return VBox.positioned(
            children: <VBoxChild>[VBoxChild(box: inner)],
            widthEm: inner.widthEm,
            heightEm: smashTop ? 0.0 : inner.heightEm,
            depthEm: smashBottom ? 0.0 : inner.depthEm,
            atomClass: node.atomClass ?? TexMathAtomClass.ord,
            span: node.span,
          );
        case 'phantom':
        case 'vphantom':
        case 'hphantom':
          final MathBox inner = _layoutSequence(
            node.children,
            innerState,
            span: node.span,
          );
          return KernBox(
            widthEm: role == 'vphantom' ? 0.0 : inner.widthEm,
            heightEm: role == 'hphantom' ? 0.0 : inner.heightEm,
            depthEm: role == 'hphantom' ? 0.0 : inner.depthEm,
            atomClass: node.atomClass ?? TexMathAtomClass.ord,
            span: node.span,
          );
        case 'rule':
          return _layoutRule(node, state);
        case 'strut':
          final double scale = _scale(state);
          return KernBox(
            widthEm: 0.0,
            heightEm: LayoutDefaults.strutHeightEm * scale,
            depthEm: LayoutDefaults.strutDepthEm * scale,
            span: node.span,
          );
        case 'raise':
          final MathBox raised = _layoutNode(node.children.first, framedState);
          return _shiftBox(
            raised,
            (double.tryParse(node.attributes['shift'] ?? '') ?? 0.0) *
                _scale(state),
            atomClass: raised.atomClass,
            span: node.span,
          );
        case 'vcenter':
          final MathBox centered = _layoutSequence(
            node.children,
            framedState,
            span: node.span,
          );
          final double axis = (constants.axisHeight / upem) * _scale(state);
          return _shiftBox(
            centered,
            axis - (centered.heightEm - centered.depthEm) / 2.0,
            atomClass: TexMathAtomClass.ord,
            span: node.span,
          );
        case 'rlap':
        case 'llap':
        case 'clap':
        case 'mathrlap':
        case 'mathllap':
        case 'mathclap':
        case 'crampedrlap':
        case 'crampedllap':
        case 'crampedclap':
          final _LayoutState lapState = role.startsWith('cramped')
              ? innerState.copyWith(style: toCrampedStyle(state.style))
              : innerState;
          final MathBox inner = _layoutSequence(
            node.children,
            lapState,
            span: node.span,
          );
          final double xOffset;
          if (role.endsWith('llap')) {
            xOffset = -inner.widthEm;
          } else if (role.endsWith('clap')) {
            xOffset = -inner.widthEm / 2.0;
          } else {
            xOffset = 0.0;
          }
          return VBox.positioned(
            children: <VBoxChild>[VBoxChild(box: inner, xEm: xOffset)],
            widthEm: 0.0,
            heightEm: inner.heightEm,
            depthEm: inner.depthEm,
            atomClass: TexMathAtomClass.ord,
            span: node.span,
          );
        case 'pmb':
          final MathBox inner = _layoutSequence(
            node.children,
            innerState,
            span: node.span,
            outerClass: node.atomClass ?? TexMathAtomClass.ord,
            preserveInnerBoundaryClass: true,
          );
          final double shiftEm = 0.0553 * _scale(state);
          return VBox.positioned(
            children: <VBoxChild>[
              VBoxChild(box: inner, xEm: 0.0),
              VBoxChild(box: inner, xEm: shiftEm),
            ],
            widthEm: inner.widthEm + shiftEm,
            heightEm: inner.heightEm,
            depthEm: inner.depthEm,
            atomClass: inner.atomClass,
            span: node.span,
          );
        case 'mathchoice':
          if (node.children.length == 4) {
            return _layoutNode(
              node.children[_mathChoiceIndex(state.style)],
              innerState,
            );
          }
          return KernBox(widthEm: 0.0, span: node.span);
        case 'textfraction':
          return _layoutNode(
            node.children.single,
            isDisplayStyle(state.style)
                ? innerState.copyWith(style: TexMathStyle.text)
                : innerState,
          ).withMetadata(atomClass: TexMathAtomClass.ord);
        case 'leftscripts':
          return _layoutLeftScripts(node, innerState);
        case 'sideset':
          return _layoutSidesetNode(node, innerState);
        case 'not':
        case 'centernot':
          return _layoutNegatedGroup(
            node,
            innerState,
            centered: role == 'centernot',
          );
        case 'cramped':
          return _layoutSequence(
            node.children,
            innerState.copyWith(style: toCrampedStyle(state.style)),
            span: node.span,
            outerClass: node.atomClass ?? TexMathAtomClass.ord,
          );
        case 'pmod':
        case 'pod':
        case 'mod':
          final double scale = _scale(state);
          final List<MathNode> kids = List<MathNode>.from(node.children);
          if (!isDisplayStyle(state.style) &&
              kids.isNotEmpty &&
              kids.first is SpaceNode) {
            // TeX uses 8mu in text/script styles vs \quad in display style.
            kids[0] = SpaceNode(span: kids.first.span, widthEm: 8.0 / 18.0);
          }
          final MathBox box = _layoutSequence(
            kids,
            innerState,
            span: node.span,
          );
          return box.withMetadata(
            atomClass: TexMathAtomClass.ord,
            shiftYEm: 0.0 * scale,
          );
        case 'shoveleft':
        case 'shoveright':
        case 'spreadlines':
        case 'texhtml':
          return _layoutSequence(
            node.children,
            innerState,
            span: node.span,
            outerClass: node.atomClass ?? TexMathAtomClass.ord,
          );
        case 'toggle':
          if (node.children.isEmpty) {
            return KernBox(widthEm: 0.0, span: node.span);
          }
          final MathBox active = _layoutNode(node.children.first, innerState);
          return HBox(
            children: <MathBox>[
              AnchorBox(id: 'toggle', span: node.span),
              active,
            ],
            atomClass: active.atomClass,
            span: node.span,
          );
        case 'mathtip':
        case 'texttip':
          if (node.children.isEmpty) {
            return KernBox(widthEm: 0.0, span: node.span);
          }
          final MathBox base = _layoutNode(node.children.first, innerState);
          return HBox(
            children: <MathBox>[
              AnchorBox(id: role, span: node.span),
              base,
            ],
            atomClass: base.atomClass,
            span: node.span,
          );
        case 'href':
        case 'class':
        case 'cssId':
        case 'style':
        case 'data':
          final String? attrVal = node.attributes[role];
          MathBox body = _layoutSequence(
            node.children,
            innerState,
            span: node.span,
            outerClass: node.atomClass ?? TexMathAtomClass.ord,
            preserveInnerBoundaryClass: true,
          );
          if (role == 'href') {
            if (attrVal != null && isSafeHrefUri(attrVal)) {
              return HBox(
                children: <MathBox>[
                  AnchorBox(
                    id: 'href:$attrVal',
                    label: attrVal,
                    hitboxWidthEm: body.widthEm,
                    hitboxHeightEm: body.heightEm,
                    hitboxDepthEm: body.depthEm,
                    span: node.span,
                  ),
                  body,
                ],
                atomClass: body.atomClass,
                colorRole: TexMathColorRole.accent,
                inheritColor: false,
                span: node.span,
              );
            }
            return body;
          }
          if (role == 'style' && attrVal != null && attrVal.isNotEmpty) {
            final ({int? fgArgb, int? bgArgb}) styleColors =
                _parseCssStyleColors(attrVal);
            if (styleColors.fgArgb != null) {
              body = body.withMetadata(
                colorRole: TexMathColorRole.custom,
                customColor: styleColors.fgArgb,
                inheritColor: false,
              );
            }
            if (styleColors.bgArgb != null) {
              body = _wrapBoxWithFrame(
                inner: body,
                padEm: 0.0,
                backgroundArgb: styleColors.bgArgb,
                borderStrokeEm: 0.0,
                borderRole: TexMathColorRole.foreground,
                borderArgb: null,
                span: node.span,
              );
            }
          }
          final String anchorId = role == 'cssId' && attrVal != null
              ? attrVal
              : '$role:${attrVal ?? ''}';
          return HBox(
            children: <MathBox>[
              AnchorBox(id: anchorId, label: attrVal, span: node.span),
              body,
            ],
            atomClass: body.atomClass,
            span: node.span,
          );
        default:
          final TexMathStyle envStyle = role == 'math'
              ? TexMathStyle.text
              : (role == 'equation' ||
                        role == 'equation*' ||
                        role == 'displaymath'
                    ? TexMathStyle.display
                    : state.style);
          return _layoutSequence(
            node.children,
            state.copyWith(
              style: envStyle,
              isTopLevel:
                  state.isTopLevel &&
                  (role == 'equation' ||
                      role == 'equation*' ||
                      role == 'math' ||
                      role == 'displaymath'),
            ),
            span: node.span,
            outerClass: node.atomClass ?? TexMathAtomClass.ord,
            leadingImplicitClass: leadingImplicitClass,
          );
      }
    }

    final _LayoutState groupState = state.copyWith(
      fontVariant: node.fontVariant,
      isTopLevel:
          state.isTopLevel && !node.isExplicitGroup && node.atomClass == null,
    );
    return _layoutSequence(
      node.children,
      groupState,
      span: node.span,
      outerClass: node.atomClass ?? TexMathAtomClass.ord,
      leadingImplicitClass: leadingImplicitClass,
      preserveInnerBoundaryClass:
          !node.isExplicitGroup && node.atomClass == null,
    );
  }

  /// Lays out `\rule`. A negative width moves back over what is before the rule
  /// and a negative height reaches down from its raised edge.
  MathBox _layoutRule(MathGroupNode node, _LayoutState state) {
    final double scale = _scale(state);
    double lengthOf(String name) =>
        (double.tryParse(node.attributes[name] ?? '') ?? 0.0) * scale;
    final double width = lengthOf('width');
    final double height = lengthOf('height');
    final double raise = lengthOf('raise');
    return VBox.positioned(
      children: <VBoxChild>[
        if (width != 0.0 && height != 0.0)
          VBoxChild(
            box: RuleBox(
              widthEm: width.abs(),
              heightEm: height.abs(),
              span: node.span,
            ),
            xEm: math.min(0.0, width),
            yEm: math.min(raise, raise + height),
          ),
      ],
      widthEm: width,
      heightEm: math.max(0.0, raise + height),
      depthEm: math.max(0.0, -raise),
      atomClass: TexMathAtomClass.ord,
      span: node.span,
    );
  }

  /// Moves [box] up by [shiftEm], with a height and depth to match.
  MathBox _shiftBox(
    MathBox box,
    double shiftEm, {
    required TexMathAtomClass atomClass,
    required SourceSpan span,
  }) => VBox.positioned(
    children: <VBoxChild>[VBoxChild(box: box, yEm: shiftEm)],
    widthEm: box.widthEm,
    heightEm: math.max(0.0, box.heightEm + shiftEm),
    depthEm: math.max(0.0, box.depthEm - shiftEm),
    atomClass: atomClass,
    italicsCorrectionEm: box.italicsCorrectionEm,
    span: span,
  );

  MathBox _layoutBoxedGroup(MathGroupNode node, _LayoutState state) {
    final MathBox inner = _layoutSequence(
      node.children,
      state,
      span: node.span,
    );
    final double scale = _scale(state);
    final double padEm = 0.20 * scale;
    final double strokeEm =
        (constants.fractionRuleThickness / upem) * 1.675 * scale;
    return _wrapBoxWithFrame(
      inner: inner,
      padEm: padEm,
      borderStrokeEm: strokeEm,
      borderRole: TexMathColorRole.foreground,
      span: node.span,
    );
  }

  MathBox _wrapBoxWithFrame({
    required MathBox inner,
    required double padEm,
    int? backgroundArgb,
    double borderStrokeEm = 0.0,
    TexMathColorRole borderRole = TexMathColorRole.foreground,
    int? borderArgb,
    SourceSpan? span,
  }) {
    final double effectiveStroke = borderStrokeEm > 0.0 ? borderStrokeEm : 0.0;
    final double halfStroke = effectiveStroke / 2.0;
    final double totalPad = padEm + effectiveStroke;
    final double outerW = inner.widthEm + 2.0 * totalPad;
    final double outerH = inner.heightEm + totalPad;
    final double outerD = inner.depthEm + totalPad;
    final List<VBoxChild> layers = <VBoxChild>[];

    if (backgroundArgb != null) {
      final double fillPad = effectiveStroke > 0.0 ? halfStroke : 0.0;
      layers.add(
        VBoxChild(
          box: RuleBox(
            widthEm: math.max(0.0, outerW - 2.0 * fillPad),
            heightEm: math.max(0.0, outerH + outerD - 2.0 * fillPad),
            colorRole: TexMathColorRole.custom,
            customColor: backgroundArgb,
            inheritColor: false,
            span: span,
          ),
          xEm: fillPad,
          yEm: -outerD + fillPad,
        ),
      );
    }

    if (effectiveStroke > 0.0) {
      layers.add(
        VBoxChild(
          box: RuleBox(
            widthEm: inner.widthEm + 2.0 * padEm + effectiveStroke,
            heightEm:
                inner.heightEm + inner.depthEm + 2.0 * padEm + effectiveStroke,
            strokeWidthEm: effectiveStroke,
            colorRole: borderRole,
            customColor: borderArgb,
            inheritColor:
                borderRole != TexMathColorRole.custom && borderArgb == null,
            span: span,
          ),
          xEm: halfStroke,
          yEm: -inner.depthEm - padEm - halfStroke,
        ),
      );
    }

    layers.add(VBoxChild(box: inner, xEm: totalPad, yEm: 0.0));
    return VBox.positioned(
      children: layers,
      widthEm: outerW,
      heightEm: outerH,
      depthEm: outerD,
      atomClass: TexMathAtomClass.ord,
      span: span,
    );
  }

  MathBox _layoutSidesetNode(MathGroupNode node, _LayoutState state) {
    if (node.children.length != 3) {
      return _layoutSequence(node.children, state, span: node.span);
    }
    final MathBox centerBox = _layoutNode(node.children[1], state);
    final MathNode? coreOpNode = _extractCoreOperator(node.children[1]);
    final MathBox? coreOpBox = coreOpNode != null
        ? (identical(coreOpNode, node.children[1])
              ? centerBox
              : _layoutNode(coreOpNode, state))
        : null;
    final MathBox? dropBase = _isCharacter(node.children[1], state)
        ? null
        : coreOpBox ?? centerBox;

    MathBox layoutSide(MathNode sideNode) {
      if (sideNode is ScriptNode && _isEmptyNode(sideNode.base)) {
        return _layoutSideScriptsWithRef(
          subscript: sideNode.subscript,
          superscript: sideNode.superscript,
          centerBox: coreOpBox ?? centerBox,
          dropBase: dropBase,
          state: state,
          span: sideNode.span,
        );
      }
      if (sideNode is MathGroupNode && sideNode.children.isNotEmpty) {
        final List<MathBox> parts = <MathBox>[];
        for (final MathNode child in sideNode.children) {
          if (child is ScriptNode && _isEmptyNode(child.base)) {
            parts.add(
              _layoutSideScriptsWithRef(
                subscript: child.subscript,
                superscript: child.superscript,
                centerBox: coreOpBox ?? centerBox,
                dropBase: dropBase,
                state: state,
                span: child.span,
              ),
            );
          } else {
            parts.add(_layoutNode(child, state));
          }
        }
        return HBox(children: parts, span: sideNode.span);
      }
      return _layoutNode(sideNode, state);
    }

    final MathBox leftBox = layoutSide(node.children[0]);
    final MathBox rightBox = layoutSide(node.children[2]);
    return HBox(
      children: <MathBox>[leftBox, centerBox, rightBox],
      atomClass: TexMathAtomClass.op,
      span: node.span,
    );
  }

  /// Lays out scripts that stand before a symbol and end where it begins, so
  /// that the narrower one stands right.
  MathBox _layoutLeftScripts(MathGroupNode node, _LayoutState state) {
    final ScriptNode scripts = node.children.single as ScriptNode;
    final double scale = _scale(state);
    final MathBox base = _layoutNode(scripts.base, state);
    final _LayoutState supState = state.nested(
      style: superscriptStyle(state.style),
    );
    final _LayoutState subState = state.nested(
      style: subscriptStyle(state.style),
    );
    final MathBox sup = _layoutNode(scripts.superscript!, supState);
    final MathBox sub = _layoutNode(scripts.subscript!, subState);

    // Each script is placed as if it held a digit, whatever it holds, so that
    // the scripts of one formula stand on the same two lines: a superscript has
    // at least the depth of a digit, and a subscript has its height.
    MathBox digitIn(_LayoutState state) =>
        _layoutNode(SymbolNode(span: node.span, value: '2'), state);
    MathBox placedAs({required double heightEm, required double depthEm}) =>
        KernBox(
          widthEm: 0.0,
          heightEm: heightEm,
          depthEm: depthEm,
          span: node.span,
        );
    final MathBox subDigit = digitIn(subState);
    final (double u, double v) = _computeSideScriptOffsets(
      dropBase: _isCharacter(scripts.base, state) ? null : base,
      supBox: placedAs(
        heightEm: sup.heightEm,
        depthEm: math.max(digitIn(supState).depthEm, sup.depthEm),
      ),
      subBox: placedAs(
        heightEm: subDigit.heightEm,
        depthEm: math.max(subDigit.depthEm, sub.depthEm),
      ),
      state: state,
    );

    final double spaceAfter = (constants.spaceAfterScript / upem) * scale;
    final double right =
        math.max(sup.widthEm, sub.widthEm) + spaceAfter - 1.5 / 18.0 * scale;
    return VBox.positioned(
      children: <VBoxChild>[
        VBoxChild(box: base),
        VBoxChild(box: sup, xEm: right - sup.widthEm, yEm: u),
        VBoxChild(box: sub, xEm: right - sub.widthEm, yEm: -v),
      ],
      widthEm: right + spaceAfter,
      atomClass: TexMathAtomClass.ord,
      span: node.span,
    );
  }

  MathBox _layoutSideScriptsWithRef({
    required MathNode? subscript,
    required MathNode? superscript,
    required MathBox centerBox,
    required MathBox? dropBase,
    required _LayoutState state,
    required SourceSpan span,
  }) {
    return _assembleSideScripts(
      baseBox: KernBox(
        widthEm: 0.0,
        heightEm: centerBox.heightEm,
        depthEm: centerBox.depthEm,
        span: span,
      ),
      dropBase: dropBase,
      isLargeOp: false,
      subscriptNode: subscript,
      superscriptNode: superscript,
      state: state,
      span: span,
    );
  }

  MathBox _layoutNegatedGroup(
    MathGroupNode node,
    _LayoutState state, {
    bool centered = false,
  }) {
    if (!centered &&
        node.children.length == 1 &&
        node.children.first is SymbolNode) {
      final SymbolNode sym = node.children.first as SymbolNode;
      final String? negated = notRemap[sym.value];
      if (negated != null) {
        return _layoutSymbolNode(
          SymbolNode(
            span: sym.span,
            value: negated,
            atomClass: sym.atomClass ?? TexMathAtomClass.rel,
            fontVariant: sym.fontVariant,
          ),
          state,
        );
      }
    }
    final List<MathNode> baseNodes =
        centered &&
            node.children.length == 1 &&
            node.children.first is SymbolNode &&
            ((node.children.first as SymbolNode).command == 'implies' ||
                (node.children.first as SymbolNode).command == 'iff')
        ? <MathNode>[
            SymbolNode(
              span: node.children.first.span,
              value: (node.children.first as SymbolNode).value,
              atomClass:
                  (node.children.first as SymbolNode).atomClass ??
                  TexMathAtomClass.rel,
              fontVariant: (node.children.first as SymbolNode).fontVariant,
            ),
          ]
        : node.children;
    final MathBox base = _layoutSequence(baseNodes, state, span: node.span);
    return _overlayNegationSlash(
      base: base,
      state: state,
      centered: centered,
      span: node.span,
    );
  }

  MathBox _overlayNegationSlash({
    required MathBox base,
    required _LayoutState state,
    required bool centered,
    required SourceSpan? span,
  }) {
    final double scale = _scale(state);
    final int slashCp =
        (centered || base.widthEm >= 1.0 * scale) &&
            font.glyphIdForCodePoint(0x29F8) != 0
        ? 0x29F8
        : 0x2F;
    final GlyphBox slash = buildGlyphBoxFromId(
      font: font,
      glyphId: font.glyphIdForCodePoint(slashCp),
      codePoint: slashCp,
      scale: scale,
      span: span,
    );
    final double slashX = (base.widthEm - slash.widthEm) / 2.0;
    final (double baseMinY, double baseMaxY) = boxVerticalInkBoundsEm(
      base,
      font,
    );
    final (double slashMinY, double slashMaxY) = boxVerticalInkBoundsEm(
      slash,
      font,
    );
    final double slashY = centered
        ? ((baseMinY + baseMaxY) / 2.0) - ((slashMinY + slashMaxY) / 2.0)
        : 0.0;
    return VBox.positioned(
      children: <VBoxChild>[
        VBoxChild(box: base),
        VBoxChild(box: slash, xEm: slashX, yEm: slashY),
      ],
      widthEm: math.max(base.widthEm, slash.widthEm),
      atomClass: TexMathAtomClass.rel,
      span: span,
    );
  }

  MathBox _layoutSymbolNode(SymbolNode node, _LayoutState state) {
    final TexMathAtomClass atomClass = node.atomClass ?? TexMathAtomClass.ord;
    final TexMathFontVariant? variant = node.fontVariant ?? state.fontVariant;
    final double scale = _scale(state);
    final int scriptLevel = scriptLevelForStyle(state.style);

    String value = node.value;
    bool needsSlashOverlay = false;
    if (node.isNegated) {
      if (notRemap.containsKey(value)) {
        value = notRemap[value]!;
      } else {
        needsSlashOverlay = true;
      }
    }

    if (value.isEmpty) {
      return KernBox(widthEm: 0.0, atomClass: atomClass, span: node.span);
    }

    final int? singleCp = singleCodePointOrNull(value);
    final MathBox symbolBox;
    if (singleCp != null) {
      final (int cp, int gid) = resolveMathGlyphCodePointAndId(
        baseCodePoint: singleCp,
        font: font,
        variant: variant,
        isTextMode: state.isTextMode,
      );
      final MathBox glyph = node.command?.startsWith('mhchemlong') ?? false
          ? _longChemicalArrow(cp, atomClass, state, node.span)
          : gid == 0
          ? _characterRow(
              <int>[singleCp],
              resolve: (_) => (cp, gid),
              state: state,
              atomClass: atomClass,
              span: node.span,
            )
          : buildGlyphBoxFromId(
              font: font,
              glyphId: gid,
              codePoint: cp,
              scale: scale,
              atomClass: atomClass,
              scriptLevel: scriptLevel,
              useOpticalScriptVariants: options.useOpticalScriptVariants,
              span: node.span,
            );
      if (!node.isNegated &&
          (node.command == 'implies' || node.command == 'iff')) {
        final double pad = thickMuSkipEm * scale;
        symbolBox = HBox(
          children: <MathBox>[
            KernBox(widthEm: pad),
            glyph,
            KernBox(widthEm: pad),
          ],
          atomClass: atomClass,
          span: node.span,
        );
      } else {
        symbolBox = glyph;
      }
    } else {
      symbolBox = _characterRow(
        value.runes,
        resolve: (int r) => resolveMathGlyphCodePointAndId(
          baseCodePoint: r,
          font: font,
          variant: variant,
          isTextMode: state.isTextMode,
        ),
        state: state,
        atomClass: atomClass,
        span: node.span,
      );
    }

    if (needsSlashOverlay) {
      return _overlayNegationSlash(
        base: symbolBox,
        state: state,
        centered: false,
        span: node.span,
      );
    }
    return symbolBox;
  }

  /// The pair of arrows [codePoint] of a reaction, drawn at least as long as
  /// the single arrow of one if the font can lengthen it.
  MathBox _longChemicalArrow(
    int codePoint,
    TexMathAtomClass atomClass,
    _LayoutState state,
    SourceSpan? span,
  ) {
    final double scale = _scale(state);
    final GlyphMetrics single = font.metricsForGlyph(
      font.glyphIdForCodePoint(0x27F6),
    );
    return buildHorizontalStretchyBox(
      font: font,
      mathTable: mathTable,
      codePoint: codePoint,
      targetWidthEm: ((single.xMax - single.xMin) / upem) * scale,
      scale: scale,
      atomClass: atomClass,
      span: span,
    );
  }

  MathBox _layoutOperatorNode(OperatorNode node, _LayoutState state) {
    final double scale = _scale(state);
    final int scriptLevel = scriptLevelForStyle(state.style);
    final String name = node.operatorName;

    final MathNode? body = node.body;
    if (body != null) {
      return _layoutNode(
        body,
        state.nested(),
      ).withMetadata(atomClass: TexMathAtomClass.op);
    }

    if (node.isExtensible) {
      final int cp = firstCodePointOr(name, 0x2192);
      return buildHorizontalStretchyBox(
        font: font,
        mathTable: mathTable,
        codePoint: cp,
        targetWidthEm: 1.0 * scale,
        scale: scale,
        atomClass: TexMathAtomClass.rel,
        span: node.span,
      );
    }

    if (node.isLarge) {
      final int? singleLargeCp = singleCodePointOrNull(name);
      if (singleLargeCp != null) {
        return buildLargeOperatorBox(
          font: font,
          mathTable: mathTable,
          codePoint: singleLargeCp,
          style: state.style,
          scale: scale,
          span: node.span,
        );
      }
      final List<MathBox> parts = <MathBox>[];
      for (final int r in name.runes) {
        if (r == 0x222B || r == 0x222E || r == 0x222F) {
          parts.add(
            buildLargeOperatorBox(
              font: font,
              mathTable: mathTable,
              codePoint: r,
              style: state.style,
              scale: scale,
              span: node.span,
            ),
          );
        } else {
          parts.add(
            buildGlyphBoxFromId(
              font: font,
              glyphId: font.glyphIdForCodePoint(r),
              codePoint: r,
              scale: scale,
              scriptLevel: scriptLevel,
              useOpticalScriptVariants: options.useOpticalScriptVariants,
              span: node.span,
            ),
          );
        }
      }
      return HBox(
        children: parts,
        atomClass: TexMathAtomClass.op,
        span: node.span,
      );
    }

    // `\operatorname` sets its own upright font, whatever alphabet encloses it.
    final TexMathFontVariant opVariant = node.isDeclared
        ? TexMathFontVariant.normal
        : (state.fontVariant == TexMathFontVariant.bold ||
              state.fontVariant == TexMathFontVariant.boldItalic)
        ? TexMathFontVariant.bold
        : (state.fontVariant == TexMathFontVariant.sansSerif ||
                  state.fontVariant == TexMathFontVariant.boldSansSerif ||
                  state.fontVariant == TexMathFontVariant.monospace
              ? state.fontVariant!
              : TexMathFontVariant.normal);
    return _characterRow(
      name.runes,
      resolve: (int r) => resolveMathGlyphCodePointAndId(
        baseCodePoint: r,
        font: font,
        variant: opVariant,
        isTextMode: true,
      ),
      spaceFor: (int r) => r == 0x2006 || r == 0x2009
          ? KernBox(widthEm: thinMuSkipEm * scale)
          : null,
      variant: opVariant,
      state: state,
      atomClass: TexMathAtomClass.op,
      span: node.span,
    );
  }

  /// Sets [codePoints] side by side.
  ///
  /// [resolve] gives the code point and glyph that draw a character, and
  /// [spaceFor] the gap that stands for one. Characters without a glyph are
  /// gathered into a [TextBox] for another font, together with the marks and
  /// joiners that follow them. Between two right-to-left words of such text the
  /// spaces join the run too, so that the words keep their order.
  MathBox _characterRow(
    Iterable<int> codePoints, {
    required (int codePoint, int glyphId) Function(int codePoint) resolve,
    MathBox? Function(int codePoint)? spaceFor,
    TexMathFontVariant? variant,
    required _LayoutState state,
    required TexMathAtomClass atomClass,
    required SourceSpan? span,
  }) {
    final double scale = _scale(state);
    final int scriptLevel = scriptLevelForStyle(state.style);
    final List<MathBox> boxes = <MathBox>[];
    final StringBuffer run = StringBuffer();
    final List<MathBox> spaces = <MathBox>[];
    bool runEndsRightToLeft = false;

    void closeRun() {
      if (run.isNotEmpty) {
        boxes.add(_textRunBox(run.toString(), variant, scale, span));
        run.clear();
      }
      runEndsRightToLeft = false;
      boxes.addAll(spaces);
      spaces.clear();
    }

    for (final int r in codePoints) {
      final MathBox? space = spaceFor?.call(r);
      if (space != null) {
        closeRun();
        boxes.add(space);
        continue;
      }
      if (run.isNotEmpty && spaces.isEmpty && joinsPreviousCharacter(r)) {
        run.writeCharCode(r);
        continue;
      }
      final (int cp, int gid) = resolve(r);
      if (gid == 0 && !isControlCharacter(r)) {
        if (isInvisibleFormatCharacter(r)) {
          continue;
        }
        final bool rightToLeft = isRightToLeft(r);
        if (spaces.isNotEmpty) {
          if (rightToLeft) {
            run.write(' ' * spaces.length);
            spaces.clear();
          } else {
            closeRun();
          }
        }
        run.writeCharCode(r);
        runEndsRightToLeft = rightToLeft;
        continue;
      }
      final GlyphBox glyph = buildGlyphBoxFromId(
        font: font,
        glyphId: gid,
        codePoint: cp,
        scale: scale,
        scriptLevel: scriptLevel,
        useOpticalScriptVariants: options.useOpticalScriptVariants,
        span: span,
      );
      if (runEndsRightToLeft && (r == 0x20 || r == 0xA0)) {
        spaces.add(glyph);
        continue;
      }
      closeRun();
      boxes.add(glyph);
    }
    closeRun();

    if (boxes.isEmpty) {
      return KernBox(widthEm: 0.0, atomClass: atomClass, span: span);
    }
    return HBox(children: boxes, atomClass: atomClass, span: span);
  }

  TextBox _textRunBox(
    String text,
    TexMathFontVariant? variant,
    double scale,
    SourceSpan? span,
  ) {
    final TexMathTextRun run = TexMathTextRun(
      text,
      isBold: switch (variant) {
        TexMathFontVariant.bold ||
        TexMathFontVariant.boldItalic ||
        TexMathFontVariant.boldSansSerif ||
        TexMathFontVariant.sansSerifBoldItalic => true,
        _ => false,
      },
      isItalic: switch (variant) {
        TexMathFontVariant.italic ||
        TexMathFontVariant.boldItalic ||
        TexMathFontVariant.sansSerifItalic ||
        TexMathFontVariant.sansSerifBoldItalic => true,
        _ => false,
      },
    );
    final double? measured = measureText?.call(run);
    final double width =
        measured != null && measured.isFinite && measured >= 0.0
        ? measured
        : estimateTextRunWidthEm(run);
    return TextBox(
      run: run,
      sizeEm: scale,
      widthEm: width * scale,
      heightEm: LayoutDefaults.textRunHeightEm * scale,
      depthEm: LayoutDefaults.textRunDepthEm * scale,
      span: span,
    );
  }

  MathBox _layoutFractionNode(FractionNode node, _LayoutState state) {
    final TexMathStyle fracStyle = node.styleOverride ?? state.style;
    final bool isDisplay = isDisplayStyle(fracStyle);
    final double scale = scaleForStyle(fracStyle, constants) * state.fontScale;

    final MathBox num = _layoutNode(
      node.numerator,
      state.nested(style: numeratorStyle(fracStyle), alignsLinesLeft: false),
    );
    final MathBox den = _layoutNode(
      node.denominator,
      state.nested(style: denominatorStyle(fracStyle), alignsLinesLeft: false),
    );

    final double axis = (constants.axisHeight / upem) * scale;
    final VBox core;

    if (node.isBevelled) {
      final double horizGap =
          (constants.skewedFractionHorizontalGap / upem) * scale;
      final double vertGap =
          (constants.skewedFractionVerticalGap / upem) * scale;
      final double targetSlashSpan = math.max(
        1.0 * scale,
        (num.heightEm + den.depthEm) * 0.9,
      );
      final MathBox slash = buildVerticalDelimiterBox(
        font: font,
        mathTable: mathTable,
        delimiter: '/',
        targetSpanEm: targetSlashSpan,
        atomClass: TexMathAtomClass.ord,
        scale: scale,
        exactSize: false,
        span: node.span,
      );
      final double slashShiftY = axis - (slash.heightEm - slash.depthEm) / 2.0;
      final double numY = axis + vertGap / 2.0 + num.depthEm;
      final double denY = axis - vertGap / 2.0 - den.heightEm;
      final double slashX = num.widthEm + horizGap / 2.0 - slash.widthEm / 2.0;
      final double denX = num.widthEm + horizGap;
      final double coreW = math.max(denX + den.widthEm, slashX + slash.widthEm);
      core = VBox.positioned(
        children: <VBoxChild>[
          VBoxChild(box: num, xEm: 0.0, yEm: numY),
          VBoxChild(box: slash, xEm: slashX, yEm: slashShiftY),
          VBoxChild(box: den, xEm: denX, yEm: denY),
        ],
        widthEm: coreW,
        atomClass: TexMathAtomClass.inner,
        span: node.span,
      );
    } else {
      final double baseTheta =
          node.ruleThicknessEm ?? (constants.fractionRuleThickness / upem);
      final double theta = baseTheta * scale;
      final double contentW = math.max(num.widthEm, den.widthEm);

      double shiftUp;
      double shiftDown;
      final List<VBoxChild> items = <VBoxChild>[];
      final double barPad = theta > 0.0
          ? (2.5 * constants.fractionRuleThickness / upem) * scale
          : 0.0;
      final double barW = contentW + 2.0 * barPad;

      if (theta > 0.0) {
        shiftUp =
            (isDisplay
                ? constants.fractionNumeratorDisplayStyleShiftUp
                : constants.fractionNumeratorShiftUp) /
            upem *
            scale;
        shiftDown =
            (isDisplay
                ? constants.fractionDenominatorDisplayStyleShiftDown
                : constants.fractionDenominatorShiftDown) /
            upem *
            scale;
        final double numGapMin =
            (isDisplay
                ? constants.fractionNumDisplayStyleGapMin
                : constants.fractionNumeratorGapMin) /
            upem *
            scale;
        final double denGapMin =
            (isDisplay
                ? constants.fractionDenomDisplayStyleGapMin
                : constants.fractionDenominatorGapMin) /
            upem *
            scale;

        final double ruleTop = axis + theta / 2.0;
        final double ruleBottom = axis - theta / 2.0;

        final double actualNumGap = (shiftUp - num.depthEm) - ruleTop;
        if (actualNumGap < numGapMin) {
          shiftUp += numGapMin - actualNumGap;
        }

        final double actualDenGap = ruleBottom - (den.heightEm - shiftDown);
        if (actualDenGap < denGapMin) {
          shiftDown += denGapMin - actualDenGap;
        }
      } else {
        shiftUp =
            (isDisplay
                ? constants.stackTopDisplayStyleShiftUp
                : constants.stackTopShiftUp) /
            upem *
            scale;
        shiftDown =
            (isDisplay
                ? constants.stackBottomDisplayStyleShiftDown
                : constants.stackBottomShiftDown) /
            upem *
            scale;
        final double gapMin =
            (isDisplay
                ? constants.stackDisplayStyleGapMin
                : constants.stackGapMin) /
            upem *
            scale;

        final double actualGap =
            (shiftUp - num.depthEm) - (den.heightEm - shiftDown);
        if (actualGap < gapMin) {
          final double deficit = (gapMin - actualGap) / 2.0;
          shiftUp += deficit;
          shiftDown += deficit;
        }
      }

      items.add(
        VBoxChild(box: num, xEm: (barW - num.widthEm) / 2.0, yEm: shiftUp),
      );
      items.add(
        VBoxChild(box: den, xEm: (barW - den.widthEm) / 2.0, yEm: -shiftDown),
      );
      if (theta > 0.0) {
        items.add(
          VBoxChild(
            box: RuleBox(widthEm: barW, heightEm: theta, span: node.span),
            xEm: 0.0,
            yEm: axis - theta / 2.0,
          ),
        );
      }

      core = VBox.positioned(
        children: items,
        widthEm: barW,
        atomClass: TexMathAtomClass.inner,
        span: node.span,
      );
    }

    final double halfSpan = math.max(core.heightEm - axis, core.depthEm + axis);
    final double delimSpan = math.max(
      2.0 * halfSpan,
      (constants.delimitedSubFormulaMinHeight / upem) * scale,
    );

    final MathBox leftDelim = buildVerticalDelimiterBox(
      font: font,
      mathTable: mathTable,
      delimiter: node.leftDelimiter,
      targetSpanEm: delimSpan,
      atomClass: TexMathAtomClass.open,
      scale: scale,
      exactSize: true,
      span: node.span,
    );
    final MathBox rightDelim = buildVerticalDelimiterBox(
      font: font,
      mathTable: mathTable,
      delimiter: node.rightDelimiter,
      targetSpanEm: delimSpan,
      atomClass: TexMathAtomClass.close,
      scale: scale,
      exactSize: true,
      span: node.span,
    );

    return HBox(
      children: <MathBox>[leftDelim, core, rightDelim],
      atomClass: TexMathAtomClass.inner,
      span: node.span,
    );
  }

  MathBox _layoutScriptNode(ScriptNode node, _LayoutState state) {
    final _LayoutState innerState = state.nested();
    final OperatorNode? baseOp = _extractCoreOperator(node.base);
    if (baseOp != null && baseOp.isExtensible) {
      return _layoutExtensibleArrowNode(node, baseOp, innerState);
    }

    final bool hasHorizAccent = _isHorizontalLimiterAccent(node.base);
    final bool useLimits;
    if (hasHorizAccent) {
      useLimits = true;
    } else if (baseOp != null && node.movableLimits) {
      useLimits =
          node.limitsAboveBelow &&
          baseOp.hasLimits &&
          (!baseOp.movableLimits || isDisplayStyle(state.style));
    } else {
      useLimits = node.limitsAboveBelow;
    }

    // Limits stack on lines that start together, and so do the labels of
    // `\underset` and its relatives.
    final _LayoutState limitState = node.movableLimits
        ? innerState
        : innerState.copyWith(alignsLinesLeft: true);
    final MathBox baseBox = _layoutNode(
      node.base,
      useLimits ? innerState.copyWith(alignsLinesLeft: true) : innerState,
    );
    if (useLimits && node.presubscript == null && node.presuperscript == null) {
      return _assembleLimitsBox(
        baseBox: baseBox,
        underNode: node.subscript,
        overNode: node.superscript,
        state: limitState,
        span: node.span,
      );
    }

    MathBox coreBox = baseBox;
    if (useLimits) {
      coreBox = _assembleLimitsBox(
        baseBox: baseBox,
        underNode: node.subscript,
        overNode: node.superscript,
        state: limitState,
        span: node.span,
      );
    }

    return _assembleSideScripts(
      baseBox: coreBox,
      dropBase: useLimits
          ? coreBox
          : _isCharacter(node.base, innerState)
          ? null
          : _unraised(node.base, coreBox),
      isLargeOp: !useLimits && baseOp != null && _isLargeOperator(baseOp),
      subscriptNode: useLimits ? null : node.subscript,
      superscriptNode: useLimits ? null : node.superscript,
      presubscriptNode: node.presubscript,
      presuperscriptNode: node.presuperscript,
      state: innerState,
      span: node.span,
    );
  }

  MathBox _layoutExtensibleArrowNode(
    ScriptNode node,
    OperatorNode arrowOp,
    _LayoutState state,
  ) {
    final double scale = _scale(state);
    final MathBox? overBox = node.superscript != null
        ? _layoutNode(
            node.superscript!,
            state.nested(style: superscriptStyle(state.style)),
          )
        : null;
    final MathBox? underBox = node.subscript != null
        ? _layoutNode(
            node.subscript!,
            state.nested(style: subscriptStyle(state.style)),
          )
        : null;

    final double labelWidth = math.max(
      overBox?.widthEm ?? 0.0,
      underBox?.widthEm ?? 0.0,
    );
    final double targetWidth = math.max(1.0 * scale, labelWidth + 0.55 * scale);
    final int cp = firstCodePointOr(arrowOp.operatorName, 0x2192);
    final MathBox arrowBox = buildHorizontalStretchyBox(
      font: font,
      mathTable: mathTable,
      codePoint: cp,
      targetWidthEm: targetWidth,
      scale: scale,
      atomClass: TexMathAtomClass.rel,
      span: node.span,
    );

    final double totalW = math.max(arrowBox.widthEm, labelWidth);
    final double gapAbove = (constants.stretchStackGapAboveMin / upem) * scale;
    final double gapBelow = (constants.stretchStackGapBelowMin / upem) * scale;
    final double shiftTopMin =
        (constants.stretchStackTopShiftUp / upem) * scale;
    final double shiftBotMin =
        (constants.stretchStackBottomShiftDown / upem) * scale;
    final (double arrowInkMin, double arrowInkMax) = boxVerticalInkBoundsEm(
      arrowBox,
      font,
    );

    final List<VBoxChild> placed = <VBoxChild>[
      VBoxChild(
        box: arrowBox,
        xEm: (totalW - arrowBox.widthEm) / 2.0,
        yEm: 0.0,
      ),
    ];

    if (overBox != null) {
      final double minBaseTop = arrowInkMax + gapAbove + overBox.depthEm;
      final double overY = math.max(minBaseTop, shiftTopMin);
      placed.add(
        VBoxChild(
          box: overBox,
          xEm: (totalW - overBox.widthEm) / 2.0,
          yEm: overY,
        ),
      );
    }

    if (underBox != null) {
      final double maxBaseBot = arrowInkMin - gapBelow - underBox.heightEm;
      final double underY = math.min(maxBaseBot, -shiftBotMin);
      placed.add(
        VBoxChild(
          box: underBox,
          xEm: (totalW - underBox.widthEm) / 2.0,
          yEm: underY,
        ),
      );
    }

    return VBox.positioned(
      children: placed,
      widthEm: totalW,
      atomClass: TexMathAtomClass.rel,
      span: node.span,
    );
  }

  MathBox _assembleLimitsBox({
    required MathBox baseBox,
    required MathNode? underNode,
    required MathNode? overNode,
    required _LayoutState state,
    required SourceSpan span,
  }) {
    final double scale = _scale(state);
    final MathBox? overBox = overNode != null
        ? _layoutNode(
            overNode,
            state.nested(style: superscriptStyle(state.style)),
          )
        : null;
    final MathBox? underBox = underNode != null
        ? _layoutNode(
            underNode,
            state.nested(style: subscriptStyle(state.style)),
          )
        : null;

    final double ic = baseBox.italicsCorrectionEm;
    final double halfIc = ic / 2.0;

    final double minLeft = math.min(
      0.0,
      math.min(
        overBox != null
            ? (baseBox.widthEm - overBox.widthEm) / 2.0 + halfIc
            : 0.0,
        underBox != null
            ? (baseBox.widthEm - underBox.widthEm) / 2.0 - halfIc
            : 0.0,
      ),
    );
    final double shiftRight = -minLeft;

    final List<VBoxChild> placed = <VBoxChild>[
      VBoxChild(box: baseBox, xEm: shiftRight, yEm: 0.0),
    ];
    double maxRight = shiftRight + baseBox.widthEm;
    double maxTop = baseBox.heightEm;
    double maxBottom = baseBox.depthEm;
    final double opPadding = 0.10 * scale;

    if (underBox != null) {
      final double underGapMin = (constants.lowerLimitGapMin / upem) * scale;
      final double underDropMin =
          (constants.lowerLimitBaselineDropMin / upem) * scale;
      final double underY = -math.max(
        baseBox.depthEm + underGapMin + underBox.heightEm,
        baseBox.depthEm + underDropMin,
      );
      final double underX =
          shiftRight + (baseBox.widthEm - underBox.widthEm) / 2.0 - halfIc;
      placed.add(VBoxChild(box: underBox, xEm: underX, yEm: underY));
      maxRight = math.max(maxRight, underX + underBox.widthEm);
      maxBottom = math.max(maxBottom, -underY + underBox.depthEm + opPadding);
    }

    if (overBox != null) {
      final double overGapMin = (constants.upperLimitGapMin / upem) * scale;
      final double overRiseMin =
          (constants.upperLimitBaselineRiseMin / upem) * scale;
      final double overY = math.max(
        baseBox.heightEm + overGapMin + overBox.depthEm,
        baseBox.heightEm + overRiseMin,
      );
      final double overX =
          shiftRight + (baseBox.widthEm - overBox.widthEm) / 2.0 + halfIc;
      placed.add(VBoxChild(box: overBox, xEm: overX, yEm: overY));
      maxRight = math.max(maxRight, overX + overBox.widthEm);
      maxTop = math.max(maxTop, overY + overBox.heightEm + opPadding);
    }

    return VBox.positioned(
      children: placed,
      widthEm: maxRight,
      heightEm: maxTop,
      depthEm: maxBottom,
      atomClass: baseBox.atomClass,
      span: span,
    );
  }

  /// How far a superscript is raised and a subscript lowered, by Appendix G
  /// Rule 18.
  ///
  /// Beside a box, scripts follow the top and the bottom of [dropBase]. Beside
  /// a single character, where it is `null`, they do not, so that the scripts
  /// of `x_i + y_i` stand on one line.
  (double u, double v) _computeSideScriptOffsets({
    required MathBox? dropBase,
    required MathBox? supBox,
    required MathBox? subBox,
    required _LayoutState state,
  }) {
    final double scale = _scale(state);
    final double supMin =
        (isCrampedStyle(state.style)
            ? constants.superscriptShiftUpCramped
            : constants.superscriptShiftUp) /
        upem *
        scale;
    final double supDropMax =
        (constants.superscriptBaselineDropMax / upem) * scale;
    final double supBottomMin = (constants.superscriptBottomMin / upem) * scale;

    final double subMin = (constants.subscriptShiftDown / upem) * scale;
    final double subTopMax = (constants.subscriptTopMax / upem) * scale;
    final double subDropMin =
        (constants.subscriptBaselineDropMin / upem) * scale;

    final double subSupGapMin = (constants.subSuperscriptGapMin / upem) * scale;
    final double supBottomMaxWithSub =
        (constants.superscriptBottomMaxWithSubscript / upem) * scale;

    double u = supBox != null
        ? math.max(
            dropBase == null
                ? supMin
                : math.max(supMin, dropBase.heightEm - supDropMax),
            supBox.depthEm + supBottomMin,
          )
        : 0.0;
    double v = subBox != null
        ? math.max(
            dropBase == null
                ? subMin
                : math.max(subMin, dropBase.depthEm + subDropMin),
            subBox.heightEm - subTopMax,
          )
        : 0.0;

    if (supBox != null && subBox != null) {
      final double gap = (u - supBox.depthEm) - (subBox.heightEm - v);
      if (gap < subSupGapMin) {
        final double deficit = subSupGapMin - gap;
        final double raise = math.max(
          0.0,
          math.min(deficit, supBottomMaxWithSub - (u - supBox.depthEm)),
        );
        u += raise;
        v += deficit - raise;
      }
    }
    return (u, v);
  }

  /// The part of [box], which [base] is laid out as, that places its scripts.
  ///
  /// Scripts beside a box that `\raise` moves stay where they would be if it had
  /// not moved.
  MathBox _unraised(MathNode base, MathBox box) {
    if (base is MathGroupNode && base.role == 'raise' && box is VBox) {
      return _unraised(base.children.first, box.placements.first.box);
    }
    return box;
  }

  /// Whether [node], laid out in [state], is one character at the size of the
  /// scripts beside it.
  ///
  /// Accents, colours, links, and commands that hide a character or change the
  /// room it takes leave it one. Text, a letter in `\vcenter`, a large operator,
  /// a sized delimiter, and a character with a line over or under it are boxes.
  bool _isCharacter(MathNode node, _LayoutState state) {
    bool isOnlyCharacter(List<MathNode> children, _LayoutState state) =>
        children.length == 1 && _isCharacter(children.single, state);

    switch (node) {
      case SymbolNode():
        return node.value.runes.length == 1 &&
            (!node.isNegated || notRemap.containsKey(node.value));
      case OperatorNode(:final MathNode? body):
        if (node.isLarge || node.isExtensible) {
          return false;
        }
        return body == null
            ? node.operatorName.runes.length == 1
            : _isCharacter(body, state);
      case AccentNode():
        return !_isBarAccent(node) && _isCharacter(node.base, state);
      case StyleNode():
        final _LayoutState inner = _styledState(node, state);
        return _scale(inner) == _scale(state) &&
            isOnlyCharacter(node.children, inner);
      case ColorNode():
        return isOnlyCharacter(node.children, state);
      case TextNode():
        // Only the mathematics in dollars can be a character.
        return node.children.length == 1 &&
            node.children.single is! TextNode &&
            (!isTextSizeBox(node.styleCommand) ||
                scriptLevelForStyle(state.style) == 0) &&
            _isCharacter(node.children.single, state);
      case MathGroupNode():
        return switch (node.role) {
          null ||
          'raise' ||
          'smash' ||
          'smash_t' ||
          'smash_b' ||
          'smash_tb' ||
          'phantom' ||
          'vphantom' ||
          'hphantom' ||
          'rlap' ||
          'llap' ||
          'clap' ||
          'mathrlap' ||
          'mathllap' ||
          'mathclap' ||
          'crampedrlap' ||
          'crampedllap' ||
          'crampedclap' ||
          'cramped' ||
          'pmb' ||
          'bbox' ||
          'not' ||
          'href' ||
          'class' ||
          'cssId' ||
          'style' ||
          'data' => isOnlyCharacter(node.children, state),
          // It holds a place in the row and no box.
          'strut' => true,
          'mathchoice' =>
            node.children.length == 4 &&
                _isCharacter(
                  node.children[_mathChoiceIndex(state.style)],
                  state,
                ),
          _ => false,
        };
      default:
        return false;
    }
  }

  /// Sets scripts at the sides of [baseBox], no further from the top and the
  /// bottom of [dropBase] than the font allows. It is `null` when the scripts
  /// belong to a character.
  MathBox _assembleSideScripts({
    required MathBox baseBox,
    required MathBox? dropBase,
    required bool isLargeOp,
    required MathNode? subscriptNode,
    required MathNode? superscriptNode,
    MathNode? presubscriptNode,
    MathNode? presuperscriptNode,
    required _LayoutState state,
    required SourceSpan span,
  }) {
    final double scale = _scale(state);
    final MathBox? supBox = superscriptNode != null
        ? _layoutNode(
            superscriptNode,
            state.nested(style: superscriptStyle(state.style)),
          )
        : null;
    final MathBox? subBox = subscriptNode != null
        ? _layoutNode(
            subscriptNode,
            state.nested(style: subscriptStyle(state.style)),
          )
        : null;
    final MathBox? preSupBox = presuperscriptNode != null
        ? _layoutNode(
            presuperscriptNode,
            state.nested(style: superscriptStyle(state.style)),
          )
        : null;
    final MathBox? preSubBox = presubscriptNode != null
        ? _layoutNode(
            presubscriptNode,
            state.nested(style: subscriptStyle(state.style)),
          )
        : null;

    if (supBox == null &&
        subBox == null &&
        preSupBox == null &&
        preSubBox == null) {
      return baseBox;
    }

    final (double u, double v) = _computeSideScriptOffsets(
      dropBase: dropBase,
      supBox: supBox,
      subBox: subBox,
      state: state,
    );
    final (double preU, double preV) = _computeSideScriptOffsets(
      dropBase: dropBase,
      supBox: preSupBox,
      subBox: preSubBox,
      state: state,
    );
    final double spaceAfter = (constants.spaceAfterScript / upem) * scale;

    final GlyphBox? baseLead = _leadingGlyph(baseBox);
    double preSupW = preSupBox?.widthEm ?? 0.0;
    double preSubW = preSubBox?.widthEm ?? 0.0;
    if (baseLead != null && baseLead.glyphId != 0) {
      if (preSupBox != null) {
        final GlyphBox? preSupTrail = _trailingGlyph(preSupBox);
        if (preSupTrail != null && preSupTrail.glyphId != 0) {
          preSupW -= _evaluatePairKern(
            base: baseLead,
            baseCorner: MathKernCorner.topLeft,
            script: preSupTrail,
            scriptCorner: MathKernCorner.bottomRight,
            scriptBaselineYEm: preU,
          );
        }
      }
      if (preSubBox != null) {
        final GlyphBox? preSubTrail = _trailingGlyph(preSubBox);
        if (preSubTrail != null && preSubTrail.glyphId != 0) {
          preSubW -= _evaluatePairKern(
            base: baseLead,
            baseCorner: MathKernCorner.bottomLeft,
            script: preSubTrail,
            scriptCorner: MathKernCorner.topRight,
            scriptBaselineYEm: -preV,
          );
        }
      }
    }
    final double preWidth = math.max(0.0, math.max(preSupW, preSubW));
    final double baseX = preWidth + (preWidth > 0.0 ? spaceAfter : 0.0);

    // OpenType MATH italics correction and 4-corner math kerns.
    double supX = isLargeOp
        ? baseX + baseBox.widthEm
        : baseX + baseBox.widthEm + baseBox.italicsCorrectionEm;
    double subX = isLargeOp
        ? baseX + math.max(0.0, baseBox.widthEm - baseBox.italicsCorrectionEm)
        : baseX + baseBox.widthEm;

    final GlyphBox? baseGlyph = _trailingGlyph(baseBox);
    if (baseGlyph != null && baseGlyph.glyphId != 0) {
      if (supBox != null) {
        final GlyphBox? supLead = _leadingGlyph(supBox);
        if (supLead != null && supLead.glyphId != 0) {
          supX += _evaluatePairKern(
            base: baseGlyph,
            baseCorner: MathKernCorner.topRight,
            script: supLead,
            scriptCorner: MathKernCorner.bottomLeft,
            scriptBaselineYEm: u,
          );
        }
      }
      if (subBox != null) {
        final GlyphBox? subLead = _leadingGlyph(subBox);
        if (subLead != null && subLead.glyphId != 0) {
          subX += _evaluatePairKern(
            base: baseGlyph,
            baseCorner: MathKernCorner.bottomRight,
            script: subLead,
            scriptCorner: MathKernCorner.topLeft,
            scriptBaselineYEm: -v,
          );
        }
      }
    }

    final List<VBoxChild> placed = <VBoxChild>[];
    if (preSupBox != null) {
      placed.add(
        VBoxChild(
          box: preSupBox,
          xEm: math.max(0.0, baseX - preSupW - spaceAfter),
          yEm: preU,
        ),
      );
    }
    if (preSubBox != null) {
      placed.add(
        VBoxChild(
          box: preSubBox,
          xEm: math.max(0.0, baseX - preSubW - spaceAfter),
          yEm: -preV,
        ),
      );
    }
    placed.add(VBoxChild(box: baseBox, xEm: baseX, yEm: 0.0));
    double maxRight = baseX + baseBox.widthEm;
    if (supBox != null) {
      placed.add(VBoxChild(box: supBox, xEm: supX, yEm: u));
      maxRight = math.max(maxRight, supX + supBox.widthEm);
    }
    if (subBox != null) {
      placed.add(VBoxChild(box: subBox, xEm: subX, yEm: -v));
      maxRight = math.max(maxRight, subX + subBox.widthEm);
    }
    final double trailingSpace = (supBox != null || subBox != null)
        ? spaceAfter
        : 0.0;

    return VBox.positioned(
      children: placed,
      widthEm: maxRight + trailingSpace,
      atomClass: baseBox.atomClass,
      span: span,
    );
  }

  double _evaluatePairKern({
    required GlyphBox base,
    required MathKernCorner baseCorner,
    required GlyphBox script,
    required MathKernCorner scriptCorner,
    required double scriptBaselineYEm,
  }) {
    final double cornerYEm;
    if (baseCorner == MathKernCorner.topRight ||
        baseCorner == MathKernCorner.topLeft) {
      cornerYEm = math.min(base.heightEm, scriptBaselineYEm - script.depthEm);
    } else {
      cornerYEm = math.max(-base.depthEm, scriptBaselineYEm + script.heightEm);
    }
    final double baseHeightUnits = (cornerYEm / base.scaleY) * upem;
    final double scriptHeightUnits =
        ((cornerYEm - scriptBaselineYEm) / script.scaleY) * upem;
    final double baseK =
        mathTable.glyphInfo.mathKern(
          base.glyphId,
          baseCorner,
          baseHeightUnits,
        ) /
        upem *
        base.scaleX;
    final double scriptK =
        mathTable.glyphInfo.mathKern(
          script.glyphId,
          scriptCorner,
          scriptHeightUnits,
        ) /
        upem *
        script.scaleX;
    return baseK + scriptK;
  }

  MathBox _layoutRadicalNode(RadicalNode node, _LayoutState state) {
    final bool isDisplay = isDisplayStyle(state.style);
    final double scale = _scale(state);
    final MathBox radicandBox = _layoutNode(
      node.radicand,
      state.nested(style: toCrampedStyle(state.style), alignsLinesLeft: true),
    );
    final MathBox radicand = _holdsLineBreak(<MathNode>[node.radicand])
        ? _alignOnLastLine(radicandBox, scale)
        : radicandBox;
    final MathBox? degree = node.index != null
        ? _layoutNode(
            node.index!,
            state.nested(
              style: TexMathStyle.scriptScript,
              alignsLinesLeft: true,
            ),
          )
        : null;

    double gap =
        (isDisplay
            ? constants.radicalDisplayStyleVerticalGap
            : constants.radicalVerticalGap) /
        upem *
        scale;
    final double theta = (constants.radicalRuleThickness / upem) * scale;
    final double extraAsc = (constants.radicalExtraAscender / upem) * scale;
    final double clearance = gap + (isDisplay ? theta / 4.0 : 0.0);

    final double reqSpan =
        radicand.heightEm + radicand.depthEm + clearance + theta;
    final MathBox surd = buildVerticalSurdBox(
      font: font,
      mathTable: mathTable,
      targetSpanEm: reqSpan,
      scale: scale,
      span: node.span,
    );

    final double actualSurdSpan = surd.heightEm + surd.depthEm;
    if (actualSurdSpan > reqSpan) {
      gap += (actualSurdSpan - reqSpan) * 0.5;
    }

    final double vinculumTop = radicand.heightEm + gap + theta;
    final double vinculumBottom = vinculumTop - theta;
    final double surdShiftY = vinculumTop - surd.heightEm;
    final double surdBottom = surdShiftY - surd.depthEm;

    double degreeX = 0.0;
    double surdX = 0.0;
    double degreeY = 0.0;

    if (degree != null) {
      final double kernBefore =
          (constants.radicalKernBeforeDegree / upem) * scale;
      final double kernAfter =
          (constants.radicalKernAfterDegree / upem) * scale;
      final double raisePct = constants.radicalDegreeBottomRaisePercent / 100.0;
      degreeY = surdBottom + (vinculumTop - surdBottom) * raisePct;

      final double rawSurdX = kernBefore + degree.widthEm + kernAfter;
      if (rawSurdX < 0.0) {
        degreeX = -rawSurdX + kernBefore;
        surdX = 0.0;
      } else {
        degreeX = kernBefore;
        surdX = rawSurdX;
      }
    }

    final double radicandX = surdX + surd.widthEm;
    final double totalW = radicandX + radicand.widthEm;
    final List<VBoxChild> placed = <VBoxChild>[
      VBoxChild(box: surd, xEm: surdX, yEm: surdShiftY),
    ];
    if (degree != null) {
      placed.add(VBoxChild(box: degree, xEm: degreeX, yEm: degreeY));
    }
    placed.add(VBoxChild(box: radicand, xEm: radicandX, yEm: 0.0));
    placed.add(
      VBoxChild(
        box: RuleBox(
          widthEm: radicand.widthEm,
          heightEm: theta,
          span: node.span,
        ),
        xEm: radicandX,
        yEm: vinculumBottom,
      ),
    );

    return VBox.positioned(
      children: placed,
      widthEm: totalW,
      heightEm: math.max(
        vinculumTop + extraAsc,
        degree != null ? degreeY + degree.heightEm : 0.0,
      ),
      depthEm: math.max(radicand.depthEm, -surdBottom),
      atomClass: TexMathAtomClass.ord,
      span: node.span,
    );
  }

  MathBox _layoutAccentNode(AccentNode node, _LayoutState state) {
    final _LayoutState innerState = state.nested(alignsLinesLeft: true);
    final double scale = _scale(state);

    // Overline and underline (`U+2015` marker from parser) follow Appendix G
    // Rule 9 via OpenType `overbar*` / `underbar*` rule constants.
    if (_isBarAccent(node)) {
      final MathBox base = _layoutNode(
        node.base,
        node.isUnder
            ? innerState
            : innerState.copyWith(style: toCrampedStyle(state.style)),
      );
      if (node.isUnder) {
        final double gap = (constants.underbarVerticalGap / upem) * scale;
        final double thick = (constants.underbarRuleThickness / upem) * scale;
        final double extra = (constants.underbarExtraDescender / upem) * scale;
        final double ruleY = -base.depthEm - gap - thick;
        return VBox.positioned(
          children: <VBoxChild>[
            VBoxChild(box: base),
            VBoxChild(
              box: RuleBox(
                widthEm: base.widthEm,
                heightEm: thick,
                span: node.span,
              ),
              xEm: 0.0,
              yEm: ruleY,
            ),
          ],
          widthEm: base.widthEm,
          heightEm: base.heightEm,
          depthEm: base.depthEm + gap + thick + extra,
          atomClass: TexMathAtomClass.ord,
          span: node.span,
        );
      } else {
        final double gap = (constants.overbarVerticalGap / upem) * scale;
        final double thick = (constants.overbarRuleThickness / upem) * scale;
        final double extra = (constants.overbarExtraAscender / upem) * scale;
        final double ruleY = base.heightEm + gap;
        return VBox.positioned(
          children: <VBoxChild>[
            VBoxChild(box: base),
            VBoxChild(
              box: RuleBox(
                widthEm: base.widthEm,
                heightEm: thick,
                span: node.span,
              ),
              xEm: 0.0,
              yEm: ruleY,
            ),
          ],
          widthEm: base.widthEm,
          heightEm: base.heightEm + gap + thick + extra,
          depthEm: base.depthEm,
          atomClass: TexMathAtomClass.ord,
          span: node.span,
        );
      }
    }

    final MathBox base = _layoutNode(
      node.base,
      node.isUnder
          ? innerState
          : innerState.copyWith(style: toCrampedStyle(state.style)),
    );
    final int accentCp = _resolveAccentCodePoint(node);
    final MathBox accentBox = node.isWide
        ? buildHorizontalStretchyBox(
            font: font,
            mathTable: mathTable,
            codePoint: accentCp,
            targetWidthEm: base.widthEm,
            scale: scale,
            span: node.span,
          )
        : buildGlyphBoxFromId(
            font: font,
            glyphId: font.glyphIdForCodePoint(accentCp),
            codePoint: accentCp,
            scale: scale,
            span: node.span,
          );

    final double baseAnchor = node.isWide
        ? base.widthEm / 2.0
        : boxTopAccentAnchorEm(base, font, mathTable);
    final double accentAnchor = node.isWide
        ? accentBox.widthEm / 2.0
        : boxTopAccentAnchorEm(accentBox, font, mathTable);
    final double accentX = baseAnchor - accentAnchor;

    final (double accInkMin, double accInkMax) = boxVerticalInkBoundsEm(
      accentBox,
      font,
    );
    final double accentBaseEm = (constants.accentBaseHeight / upem) * scale;
    final double flattenedBaseEm =
        (constants.flattenedAccentBaseHeight / upem) * scale;
    final double effectiveAccentBaseEm = accentBaseEm > 0.0
        ? accentBaseEm
        : flattenedBaseEm;
    final double gap =
        ((node.isUnder
                ? constants.underbarVerticalGap
                : constants.overbarVerticalGap) /
            upem) *
        scale;
    final double accentY;
    if (node.isUnder) {
      accentY = -base.depthEm - gap - accInkMax;
    } else if (effectiveAccentBaseEm > 0.0 &&
        accInkMin >= effectiveAccentBaseEm * 0.5) {
      // TeX Appendix G Rule 12 / OpenType MATH: accents designed at x-height
      // align directly over bases up to accentBaseHeight and shift only by the
      // excess height above it (falling back to flattenedAccentBaseHeight when
      // accentBaseHeight is unset).
      final double delta = math.min(base.heightEm, effectiveAccentBaseEm);
      accentY = base.heightEm - delta;
    } else {
      accentY = base.heightEm + gap - accInkMin;
    }

    return VBox.positioned(
      children: <VBoxChild>[
        VBoxChild(box: base, xEm: 0.0, yEm: 0.0),
        VBoxChild(box: accentBox, xEm: accentX, yEm: accentY),
      ],
      widthEm: node.isWide
          ? math.max(base.widthEm, accentX + accentBox.widthEm)
          : base.widthEm,
      atomClass: base.atomClass,
      span: node.span,
    );
  }

  int _resolveAccentCodePoint(AccentNode node) {
    final int rawCp = firstCodePointOr(node.accent, 0x02C6);
    if (node.isWide) {
      switch (rawCp) {
        case 0x005E:
        case 0x02C6:
          return 0x0302;
        case 0x007E:
        case 0x02DC:
          return 0x0303;
        default:
          return rawCp;
      }
    }
    switch (rawCp) {
      case 0x005E:
        return 0x02C6;
      case 0x007E:
        return 0x02DC;
      case 0x2192:
        return 0x20D7;
      default:
        return rawCp;
    }
  }

  MathBox _layoutDelimiterNode(DelimiterNode node, _LayoutState state) {
    final _LayoutState innerState = state.nested();
    final double scale = _scale(state);
    final double axis = (constants.axisHeight / upem) * scale;

    // Standalone manual delimiter commands (`\bigl(`, `\bigr)`, `\bigm|`).
    if (node.children.isEmpty && node.fixedSizeEm != null) {
      final bool hasLeft = node.leftDelimiter != null;
      final bool hasRight = node.rightDelimiter != null;
      final String? delim = hasLeft ? node.leftDelimiter : node.rightDelimiter;
      final TexMathAtomClass atomClass =
          node.atomClass ??
          (hasLeft && !hasRight
              ? TexMathAtomClass.open
              : (!hasLeft && hasRight
                    ? TexMathAtomClass.close
                    : TexMathAtomClass.ord));
      return buildVerticalDelimiterBox(
        font: font,
        mathTable: mathTable,
        delimiter: delim,
        targetSpanEm: 0.0,
        atomClass: atomClass,
        scale: scale,
        fixedSizeEm: node.fixedSizeEm,
        isNullDelimiterSpace: false,
        span: node.span,
      );
    }

    // Split direct children around any `\middle` stretchy markers so we measure
    // non-delimiter content first and stretch `\left`, `\middle`, `\right`.
    final List<MathNode> segmentNodes = <MathNode>[];
    final List<({int segmentIndex, SymbolNode symbol})> middleMarkers =
        <({int segmentIndex, SymbolNode symbol})>[];
    final List<List<MathNode>> segments = <List<MathNode>>[<MathNode>[]];

    for (final MathNode child in node.children) {
      if (child is SymbolNode &&
          (child.command == 'middle' || child.isStretchy)) {
        middleMarkers.add((segmentIndex: segments.length - 1, symbol: child));
        segments.add(<MathNode>[]);
      } else {
        segments.last.add(child);
      }
    }

    final List<MathBox> segmentBoxes = <MathBox>[];
    double maxHeight = 0.0;
    double maxDepth = 0.0;
    for (final List<MathNode> seg in segments) {
      final MathBox segBox = seg.isEmpty
          ? const KernBox(widthEm: 0.0)
          : _layoutSequence(
              seg,
              innerState,
              span: node.span,
              preserveInnerBoundaryClass: true,
            );
      segmentBoxes.add(segBox);
      if (segBox.heightEm > maxHeight) {
        maxHeight = segBox.heightEm;
      }
      if (segBox.depthEm > maxDepth) {
        maxDepth = segBox.depthEm;
      }
      segmentNodes.addAll(seg);
    }

    final double halfSpan = math.max(maxHeight - axis, maxDepth + axis);
    final double targetSpan = math.max(
      2.0 * halfSpan,
      (constants.delimitedSubFormulaMinHeight / upem) * scale * 0.77,
    );

    final List<MathBox> assembled = <MathBox>[];
    if (node.leftDelimiter != null || node.fixedSizeEm == null) {
      assembled.add(
        buildVerticalDelimiterBox(
          font: font,
          mathTable: mathTable,
          delimiter: node.leftDelimiter,
          targetSpanEm: targetSpan,
          atomClass: TexMathAtomClass.open,
          scale: scale,
          fixedSizeEm: node.fixedSizeEm,
          span: node.span,
        ),
      );
    }

    for (int i = 0; i < segmentBoxes.length; i++) {
      if (segmentBoxes[i].widthEm > 0.0 ||
          segmentBoxes[i].heightEm > 0.0 ||
          segmentBoxes[i].depthEm > 0.0) {
        assembled.add(segmentBoxes[i]);
      }
      if (i < middleMarkers.length) {
        final SymbolNode midSym = middleMarkers[i].symbol;
        assembled.add(
          buildVerticalDelimiterBox(
            font: font,
            mathTable: mathTable,
            delimiter: midSym.value,
            targetSpanEm: targetSpan,
            atomClass: midSym.atomClass ?? TexMathAtomClass.rel,
            scale: scale,
            fixedSizeEm: node.fixedSizeEm,
            isNullDelimiterSpace: false,
            span: midSym.span,
          ),
        );
      }
    }

    if (node.rightDelimiter != null || node.fixedSizeEm == null) {
      assembled.add(
        buildVerticalDelimiterBox(
          font: font,
          mathTable: mathTable,
          delimiter: node.rightDelimiter,
          targetSpanEm: targetSpan,
          atomClass: TexMathAtomClass.close,
          scale: scale,
          fixedSizeEm: node.fixedSizeEm,
          span: node.span,
        ),
      );
    }

    return HBox(
      children: assembled,
      atomClass: TexMathAtomClass.inner,
      span: node.span,
    );
  }

  MathBox _layoutTextNode(TextNode node, _LayoutState outerState) {
    // `\mbox` and `\hbox` leave the size of the script they stand in.
    final _LayoutState state = isTextSizeBox(node.styleCommand)
        ? outerState.copyWith(style: TexMathStyle.text)
        : outerState;
    final TexMathFontVariant? textVariant = node.styleCommand == null
        ? state.fontVariant
        : textStyleFontVariant(node.styleCommand);
    final _LayoutState textState = state.copyWith(
      fontVariant: textVariant,
      clearFontVariant: textVariant == null,
      isTextMode: true,
    );

    if (node.children.isNotEmpty) {
      final List<MathBox> boxes = <MathBox>[];
      for (final MathNode child in node.children) {
        if (child is TextNode) {
          boxes.add(_layoutTextNode(child, textState));
        } else {
          // Embedded `$...$` inline math drops back to math mode.
          boxes.add(
            _layoutNode(
              child,
              state.copyWith(isTextMode: false, clearFontVariant: true),
            ),
          );
        }
      }
      return HBox(
        children: boxes,
        atomClass: TexMathAtomClass.ord,
        span: node.span,
      );
    }

    final bool useNbspForSpace =
        node.styleCommand != 'texttt' && font.glyphIdForCodePoint(0x00A0) != 0;
    final int fallbackSpaceCp = font.glyphIdForCodePoint(0x20) != 0
        ? 0x20
        : 0x00A0;
    return _characterRow(
      node.text.runes,
      resolve: (int r) => resolveMathGlyphCodePointAndId(
        baseCodePoint: r == 0x20
            ? (useNbspForSpace ? 0x00A0 : fallbackSpaceCp)
            : r,
        font: font,
        variant: textVariant,
        isTextMode: true,
      ),
      variant: textVariant,
      state: state,
      atomClass: TexMathAtomClass.ord,
      span: node.span,
    );
  }

  /// Returns [box] in the foreground colour of [node].
  MathBox _withForeground(ColorNode node, MathBox box) {
    if (node.colorValue == null && node.role == TexMathColorRole.custom) {
      return box;
    }
    final int? customArgb = resolveColorSpecArgb(node.colorValue);
    return box.withMetadata(
      colorRole: customArgb != null ? TexMathColorRole.custom : node.role,
      customColor: customArgb,
      inheritColor: false,
    );
  }

  MathBox _layoutColorNode(ColorNode node, _LayoutState state) {
    final int? bgArgb = resolveColorSpecArgb(node.backgroundColor);
    final int? borderArgb = resolveColorSpecArgb(node.borderColor);
    final bool hasBox = bgArgb != null || borderArgb != null;

    final MathBox inner = _layoutSequence(
      node.children,
      hasBox ? state.nested(alignsLinesLeft: true) : state,
      span: node.span,
      preserveInnerBoundaryClass: !hasBox,
    );

    final MathBox coloredInner = _withForeground(node, inner);

    if (!hasBox) {
      return coloredInner;
    }

    final double scale = _scale(state);
    final double padEm = 0.30 * scale;
    final double strokeEm = borderArgb != null
        ? (constants.fractionRuleThickness / upem) * 1.675 * scale
        : 0.0;
    return _wrapBoxWithFrame(
      inner: coloredInner,
      padEm: padEm,
      backgroundArgb: bgArgb,
      borderStrokeEm: strokeEm,
      borderRole: borderArgb != null
          ? TexMathColorRole.custom
          : TexMathColorRole.foreground,
      borderArgb: borderArgb,
      span: node.span,
    );
  }

  MathBox _layoutBboxGroup(MathGroupNode node, _LayoutState state) {
    final MathBox inner = _layoutSequence(
      node.children,
      state,
      span: node.span,
    );
    final double scale = _scale(state);
    final int? bgArgb = resolveColorSpecArgb(node.attributes['background']);
    final double padEm = parseCssLengthToEm(
      node.attributes['padding'],
      scale,
      exFactor: _exFactor,
    );

    double strokeEm = 0.0;
    int? borderArgb;
    final String? rawBorder = node.attributes['border'];
    if (rawBorder != null && rawBorder.isNotEmpty) {
      final double defaultStroke =
          (constants.fractionRuleThickness / upem) * 1.675 * scale;
      strokeEm = defaultStroke;
      bool sawNone = false;
      for (final String token in rawBorder.split(_whitespacePattern)) {
        final String lower = token.trim().toLowerCase();
        if (lower.isEmpty ||
            lower == 'solid' ||
            lower == 'dashed' ||
            lower == 'dotted') {
          continue;
        }
        if (lower == 'none' || lower == 'hidden') {
          sawNone = true;
          continue;
        }
        if (_startsWithAsciiDigit(lower)) {
          strokeEm = parseCssLengthToEm(lower, scale, exFactor: _exFactor);
          continue;
        }
        final int? parsedColor = resolveColorSpecArgb(token);
        if (parsedColor != null) {
          borderArgb = parsedColor;
        }
      }
      if (sawNone) {
        strokeEm = 0.0;
      }
    }

    if (bgArgb == null && strokeEm <= 0.0 && padEm <= 0.0) {
      return inner;
    }

    return _wrapBoxWithFrame(
      inner: inner,
      padEm: padEm,
      backgroundArgb: bgArgb,
      borderStrokeEm: strokeEm,
      borderRole: borderArgb != null
          ? TexMathColorRole.custom
          : TexMathColorRole.foreground,
      borderArgb: borderArgb,
      span: node.span,
    );
  }

  MathBox _layoutCancelGroup(
    MathGroupNode node,
    _LayoutState state,
    String role,
  ) {
    if (node.children.isEmpty) {
      return KernBox(widthEm: 0.0, span: node.span);
    }
    final MathBox body = _layoutNode(node.children.first, state);
    final double scale = _scale(state);
    final double strokeEm =
        (constants.fractionRuleThickness / upem) * 1.5 * scale;
    final double padY = 0.05 * scale;
    final double x0 = 0.0;
    final double x1 = math.max(body.widthEm, 0.25 * scale);
    final double y0 = -body.depthEm - padY;
    final double y1 = body.heightEm + padY;

    final List<VBoxChild> placed = <VBoxChild>[
      VBoxChild(box: body, xEm: 0.0, yEm: 0.0),
    ];

    if (role == 'cancel' || role == 'xcancel' || role == 'cancelto') {
      placed.add(
        VBoxChild(
          box: _lineStrokeGlyphBox(
            x0: x0,
            y0: y0,
            x1: x1,
            y1: y1,
            thicknessEm: strokeEm,
            span: node.span,
          ),
        ),
      );
    }
    if (role == 'bcancel' || role == 'xcancel') {
      placed.add(
        VBoxChild(
          box: _lineStrokeGlyphBox(
            x0: x0,
            y0: y1,
            x1: x1,
            y1: y0,
            thicknessEm: strokeEm,
            span: node.span,
          ),
        ),
      );
    }

    double totalW = math.max(body.widthEm, x1);
    double totalH = math.max(body.heightEm, y1);
    double totalD = math.max(body.depthEm, -y0);

    if (role == 'cancelto') {
      placed.add(
        VBoxChild(
          box: _arrowHeadGlyphBox(
            x0: x0,
            y0: y0,
            x1: x1,
            y1: y1,
            sizeEm: 0.20 * scale,
            span: node.span,
          ),
        ),
      );
      if (node.children.length >= 2) {
        final MathBox target = _layoutNode(
          node.children[1],
          state.copyWith(style: superscriptStyle(state.style)),
        );
        final double tx = x1 + 0.06 * scale;
        final double ty = y1 - target.depthEm * 0.25;
        placed.add(VBoxChild(box: target, xEm: tx, yEm: ty));
        totalW = math.max(totalW, tx + target.widthEm);
        totalH = math.max(totalH, ty + target.heightEm);
        totalD = math.max(totalD, -ty + target.depthEm);
      }
    }

    return VBox.positioned(
      children: placed,
      widthEm: totalW,
      heightEm: totalH,
      depthEm: totalD,
      atomClass: TexMathAtomClass.ord,
      span: node.span,
    );
  }

  MathBox _layoutEncloseGroup(MathGroupNode node, _LayoutState state) {
    final MathBox inner = _layoutSequence(
      node.children,
      state,
      span: node.span,
    );
    final double scale = _scale(state);
    final double strokeEm =
        (constants.fractionRuleThickness / upem) * 1.5 * scale;
    final String rawNotation = node.attributes['notation'] ?? '';
    final Set<String> notations = rawNotation
        .split(_notationSeparatorPattern)
        .where((String s) => s.isNotEmpty)
        .toSet();

    if (notations.isEmpty) {
      return inner;
    }

    final int? customStrokeArgb = _extractEncloseColorArgb(
      node.attributes['style'],
    );
    final TexMathColorRole strokeRole = customStrokeArgb != null
        ? TexMathColorRole.custom
        : TexMathColorRole.foreground;
    final bool inheritStroke = customStrokeArgb == null;

    final bool needsPad = notations.any(
      (String n) =>
          n == 'box' ||
          n == 'roundedbox' ||
          n == 'circle' ||
          n == 'left' ||
          n == 'right' ||
          n == 'top' ||
          n == 'bottom' ||
          n == 'actuarial' ||
          n == 'madruwb' ||
          n == 'longdiv' ||
          n == 'radical' ||
          n == 'phasorangle',
    );
    final bool hasCircle = notations.contains('circle');
    final double padX = hasCircle
        ? 0.24 * scale
        : (needsPad ? 0.16 * scale : 0.0);
    final double padY = hasCircle
        ? 0.20 * scale
        : (needsPad ? 0.14 * scale : 0.0);
    final double leftExtra =
        (notations.contains('phasorangle') ||
            notations.contains('longdiv') ||
            notations.contains('radical'))
        ? 0.22 * scale
        : 0.0;

    final double xOffset = padX + leftExtra;
    final double totalW = xOffset + inner.widthEm + padX;
    final double totalH = inner.heightEm + padY;
    final double totalD = inner.depthEm + padY;
    final double fullH = totalH + totalD;
    final double leftEdge = 0.0;
    final double rightEdge = totalW;
    final double bottomY = -totalD;
    final double topY = totalH;

    final List<VBoxChild> placed = <VBoxChild>[
      VBoxChild(box: inner, xEm: xOffset, yEm: 0.0),
    ];

    void addRule(double x, double y, double w, double h) {
      placed.add(
        VBoxChild(
          box: RuleBox(
            widthEm: w,
            heightEm: h,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
          xEm: x,
          yEm: y,
        ),
      );
    }

    if (notations.contains('box')) {
      placed.add(
        VBoxChild(
          box: RuleBox(
            widthEm: math.max(0.0, totalW - strokeEm),
            heightEm: math.max(0.0, fullH - strokeEm),
            strokeWidthEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
          xEm: strokeEm / 2.0,
          yEm: bottomY + strokeEm / 2.0,
        ),
      );
    }
    if (notations.contains('roundedbox')) {
      placed.add(
        VBoxChild(
          box: _roundedRectStrokeGlyphBox(
            widthEm: totalW,
            bottomYEm: bottomY,
            topYEm: topY,
            radiusEm: math.min(0.22 * scale, math.min(totalW, fullH) * 0.35),
            thicknessEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
        ),
      );
    }
    if (hasCircle) {
      placed.add(
        VBoxChild(
          box: _ellipseStrokeGlyphBox(
            cxEm: totalW / 2.0,
            cyEm: (bottomY + topY) / 2.0,
            rxEm: totalW / 2.0,
            ryEm: fullH / 2.0,
            thicknessEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
        ),
      );
    }
    if (notations.contains('top') || notations.contains('actuarial')) {
      addRule(leftEdge, topY - strokeEm, totalW, strokeEm);
    }
    if (notations.contains('bottom') || notations.contains('madruwb')) {
      addRule(leftEdge, bottomY, totalW, strokeEm);
    }
    if (notations.contains('left')) {
      addRule(leftEdge, bottomY, strokeEm, fullH);
    }
    if (notations.contains('right') ||
        notations.contains('actuarial') ||
        notations.contains('madruwb')) {
      addRule(rightEdge - strokeEm, bottomY, strokeEm, fullH);
    }
    if (notations.contains('horizontalstrike')) {
      addRule(
        leftEdge,
        (bottomY + topY) / 2.0 - strokeEm / 2.0,
        totalW,
        strokeEm,
      );
    }
    if (notations.contains('verticalstrike')) {
      addRule(totalW / 2.0 - strokeEm / 2.0, bottomY, strokeEm, fullH);
    }
    if (notations.contains('updiagonalstrike') ||
        notations.contains('updiagonalarrow') ||
        notations.contains('northeastarrow')) {
      placed.add(
        VBoxChild(
          box: _lineStrokeGlyphBox(
            x0: leftEdge,
            y0: bottomY,
            x1: rightEdge,
            y1: topY,
            thicknessEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
        ),
      );
      if (notations.contains('updiagonalarrow') ||
          notations.contains('northeastarrow')) {
        placed.add(
          VBoxChild(
            box: _arrowHeadGlyphBox(
              x0: leftEdge,
              y0: bottomY,
              x1: rightEdge,
              y1: topY,
              sizeEm: 0.20 * scale,
              colorRole: strokeRole,
              customColor: customStrokeArgb,
              inheritColor: inheritStroke,
              span: node.span,
            ),
          ),
        );
      }
    }
    if (notations.contains('downdiagonalstrike')) {
      placed.add(
        VBoxChild(
          box: _lineStrokeGlyphBox(
            x0: leftEdge,
            y0: topY,
            x1: rightEdge,
            y1: bottomY,
            thicknessEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
        ),
      );
    }
    if (notations.contains('phasorangle')) {
      final double legX = math.max(leftExtra, 0.25 * scale);
      placed.add(
        VBoxChild(
          box: _lineStrokeGlyphBox(
            x0: leftEdge,
            y0: bottomY,
            x1: legX,
            y1: topY,
            thicknessEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
        ),
      );
      addRule(leftEdge, bottomY, totalW, strokeEm);
    }
    if (notations.contains('longdiv')) {
      final double barX = math.max(leftExtra * 0.6, 0.14 * scale);
      placed.add(
        VBoxChild(
          box: _lineStrokeGlyphBox(
            x0: leftEdge,
            y0: bottomY,
            x1: barX,
            y1: topY,
            thicknessEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
        ),
      );
      addRule(barX, topY - strokeEm, totalW - barX, strokeEm);
    }
    if (notations.contains('radical')) {
      final double midX = leftExtra * 0.35;
      final double topX = leftExtra;
      final double midY = (bottomY + topY) * 0.5;
      placed.add(
        VBoxChild(
          box: _lineStrokeGlyphBox(
            x0: leftEdge,
            y0: midY,
            x1: midX,
            y1: bottomY,
            thicknessEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
        ),
      );
      placed.add(
        VBoxChild(
          box: _lineStrokeGlyphBox(
            x0: midX,
            y0: bottomY,
            x1: topX,
            y1: topY,
            thicknessEm: strokeEm,
            colorRole: strokeRole,
            customColor: customStrokeArgb,
            inheritColor: inheritStroke,
            span: node.span,
          ),
        ),
      );
      addRule(topX, topY - strokeEm, totalW - topX, strokeEm);
    }

    return VBox.positioned(
      children: placed,
      widthEm: totalW,
      heightEm: totalH,
      depthEm: totalD,
      atomClass: TexMathAtomClass.ord,
      span: node.span,
    );
  }

  GlyphBox _lineStrokeGlyphBox({
    required double x0,
    required double y0,
    required double x1,
    required double y1,
    required double thicknessEm,
    TexMathColorRole colorRole = TexMathColorRole.foreground,
    int? customColor,
    bool inheritColor = true,
    SourceSpan? span,
  }) {
    final double dx = x1 - x0;
    final double dy = y1 - y0;
    final double len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-6) {
      return GlyphBox(
        glyphId: 0,
        codePoint: 0,
        widthEm: 0.0,
        heightEm: 0.0,
        depthEm: 0.0,
        advanceEm: 0.0,
        outline: const GlyphOutline(glyphId: 0, commands: <PathCommand>[]),
        span: span,
      );
    }
    final double nx = (-dy / len) * (thicknessEm / 2.0);
    final double ny = (dx / len) * (thicknessEm / 2.0);
    final GlyphOutline outline = GlyphOutline.cached(
      glyphId: 0,
      commands: <PathCommand>[
        MoveTo((x0 + nx) * upem, (y0 + ny) * upem),
        LineTo((x1 + nx) * upem, (y1 + ny) * upem),
        LineTo((x1 - nx) * upem, (y1 - ny) * upem),
        LineTo((x0 - nx) * upem, (y0 - ny) * upem),
        const ClosePath(),
      ],
    );
    return GlyphBox(
      glyphId: 0,
      codePoint: 0,
      widthEm: 0.0,
      heightEm: 0.0,
      depthEm: 0.0,
      advanceEm: 0.0,
      outline: outline,
      colorRole: colorRole,
      customColor: customColor,
      inheritColor: inheritColor,
      span: span,
    );
  }

  GlyphBox _arrowHeadGlyphBox({
    required double x0,
    required double y0,
    required double x1,
    required double y1,
    required double sizeEm,
    TexMathColorRole colorRole = TexMathColorRole.foreground,
    int? customColor,
    bool inheritColor = true,
    SourceSpan? span,
  }) {
    final double dx = x1 - x0;
    final double dy = y1 - y0;
    final double len = math.sqrt(dx * dx + dy * dy);
    if (len < 1e-6) {
      return GlyphBox(
        glyphId: 0,
        codePoint: 0,
        widthEm: 0.0,
        heightEm: 0.0,
        depthEm: 0.0,
        advanceEm: 0.0,
        outline: const GlyphOutline(glyphId: 0, commands: <PathCommand>[]),
        span: span,
      );
    }
    final double ux = dx / len;
    final double uy = dy / len;
    final double px = -uy;
    final double py = ux;
    final double backX = x1 - ux * sizeEm;
    final double backY = y1 - uy * sizeEm;
    final double wing = sizeEm * 0.48;
    final GlyphOutline outline = GlyphOutline.cached(
      glyphId: 0,
      commands: <PathCommand>[
        MoveTo(x1 * upem, y1 * upem),
        LineTo((backX + px * wing) * upem, (backY + py * wing) * upem),
        LineTo(
          (backX - ux * sizeEm * 0.15) * upem,
          (backY - uy * sizeEm * 0.15) * upem,
        ),
        LineTo((backX - px * wing) * upem, (backY - py * wing) * upem),
        const ClosePath(),
      ],
    );
    return GlyphBox(
      glyphId: 0,
      codePoint: 0,
      widthEm: 0.0,
      heightEm: 0.0,
      depthEm: 0.0,
      advanceEm: 0.0,
      outline: outline,
      colorRole: colorRole,
      customColor: customColor,
      inheritColor: inheritColor,
      span: span,
    );
  }

  GlyphBox _ellipseStrokeGlyphBox({
    required double cxEm,
    required double cyEm,
    required double rxEm,
    required double ryEm,
    required double thicknessEm,
    TexMathColorRole colorRole = TexMathColorRole.foreground,
    int? customColor,
    bool inheritColor = true,
    SourceSpan? span,
  }) {
    const double k = 0.5522847498;
    final double halfT = thicknessEm / 2.0;
    final double orx = (rxEm + halfT) * upem;
    final double ory = (ryEm + halfT) * upem;
    final double irx = math.max(0.0, rxEm - halfT) * upem;
    final double iry = math.max(0.0, ryEm - halfT) * upem;
    final double cx = cxEm * upem;
    final double cy = cyEm * upem;

    final GlyphOutline outline = GlyphOutline.cached(
      glyphId: 0,
      commands: <PathCommand>[
        // Outer ellipse counter-clockwise
        MoveTo(cx + orx, cy),
        CubicTo(cx + orx, cy + k * ory, cx + k * orx, cy + ory, cx, cy + ory),
        CubicTo(cx - k * orx, cy + ory, cx - orx, cy + k * ory, cx - orx, cy),
        CubicTo(cx - orx, cy - k * ory, cx - k * orx, cy - ory, cx, cy - ory),
        CubicTo(cx + k * orx, cy - ory, cx + orx, cy - k * ory, cx + orx, cy),
        const ClosePath(),
        // Inner ellipse clockwise
        MoveTo(cx + irx, cy),
        CubicTo(cx + irx, cy - k * iry, cx + k * irx, cy - iry, cx, cy - iry),
        CubicTo(cx - k * irx, cy - iry, cx - irx, cy - k * iry, cx - irx, cy),
        CubicTo(cx - irx, cy + k * iry, cx - k * irx, cy + iry, cx, cy + iry),
        CubicTo(cx + k * irx, cy + iry, cx + irx, cy + k * iry, cx + irx, cy),
        const ClosePath(),
      ],
    );
    return GlyphBox(
      glyphId: 0,
      codePoint: 0,
      widthEm: 0.0,
      heightEm: 0.0,
      depthEm: 0.0,
      advanceEm: 0.0,
      outline: outline,
      colorRole: colorRole,
      customColor: customColor,
      inheritColor: inheritColor,
      span: span,
    );
  }

  GlyphBox _roundedRectStrokeGlyphBox({
    required double widthEm,
    required double bottomYEm,
    required double topYEm,
    required double radiusEm,
    required double thicknessEm,
    TexMathColorRole colorRole = TexMathColorRole.foreground,
    int? customColor,
    bool inheritColor = true,
    SourceSpan? span,
  }) {
    const double k = 0.5522847498;
    final double halfT = thicknessEm / 2.0;
    final double ox0 = (0.0 - halfT) * upem;
    final double ox1 = (widthEm + halfT) * upem;
    final double oy0 = (bottomYEm - halfT) * upem;
    final double oy1 = (topYEm + halfT) * upem;
    final double or = (radiusEm + halfT) * upem;

    final double ix0 = (0.0 + halfT) * upem;
    final double ix1 = (widthEm - halfT) * upem;
    final double iy0 = (bottomYEm + halfT) * upem;
    final double iy1 = (topYEm - halfT) * upem;
    final double ir = math.max(0.0, radiusEm - halfT) * upem;

    final GlyphOutline outline = GlyphOutline.cached(
      glyphId: 0,
      commands: <PathCommand>[
        // Outer rounded rect counter-clockwise
        MoveTo(ox0 + or, oy0),
        LineTo(ox1 - or, oy0),
        CubicTo(
          ox1 - or * (1.0 - k),
          oy0,
          ox1,
          oy0 + or * (1.0 - k),
          ox1,
          oy0 + or,
        ),
        LineTo(ox1, oy1 - or),
        CubicTo(
          ox1,
          oy1 - or * (1.0 - k),
          ox1 - or * (1.0 - k),
          oy1,
          ox1 - or,
          oy1,
        ),
        LineTo(ox0 + or, oy1),
        CubicTo(
          ox0 + or * (1.0 - k),
          oy1,
          ox0,
          oy1 - or * (1.0 - k),
          ox0,
          oy1 - or,
        ),
        LineTo(ox0, oy0 + or),
        CubicTo(
          ox0,
          oy0 + or * (1.0 - k),
          ox0 + or * (1.0 - k),
          oy0,
          ox0 + or,
          oy0,
        ),
        const ClosePath(),
        // Inner rounded rect clockwise
        MoveTo(ix0 + ir, iy0),
        CubicTo(
          ix0 + ir * (1.0 - k),
          iy0,
          ix0,
          iy0 + ir * (1.0 - k),
          ix0,
          iy0 + ir,
        ),
        LineTo(ix0, iy1 - ir),
        CubicTo(
          ix0,
          iy1 - ir * (1.0 - k),
          ix0 + ir * (1.0 - k),
          iy1,
          ix0 + ir,
          iy1,
        ),
        LineTo(ix1 - ir, iy1),
        CubicTo(
          ix1 - ir * (1.0 - k),
          iy1,
          ix1,
          iy1 - ir * (1.0 - k),
          ix1,
          iy1 - ir,
        ),
        LineTo(ix1, iy0 + ir),
        CubicTo(
          ix1,
          iy0 + ir * (1.0 - k),
          ix1 - ir * (1.0 - k),
          iy0,
          ix1 - ir,
          iy0,
        ),
        LineTo(ix0 + ir, iy0),
        const ClosePath(),
      ],
    );
    return GlyphBox(
      glyphId: 0,
      codePoint: 0,
      widthEm: 0.0,
      heightEm: 0.0,
      depthEm: 0.0,
      advanceEm: 0.0,
      outline: outline,
      colorRole: colorRole,
      customColor: customColor,
      inheritColor: inheritColor,
      span: span,
    );
  }

  MathBox _layoutTagNode(TagNode node, _LayoutState state) {
    if (node.isLabelDefinition) {
      return AnchorBox(
        id: node.label,
        label: labels[node.label],
        span: node.span,
      );
    }

    if (node.isReference) {
      final String text = node.isStarred ? node.label : '(${node.label})';
      final MathBox textBox = _layoutTextNode(
        TextNode(span: node.span, text: text, styleCommand: 'textrm'),
        state,
      );
      final String target = node.targetId ?? node.label;
      return HBox(
        children: <MathBox>[
          AnchorBox(
            id: 'ref:$target',
            label: target,
            hitboxWidthEm: textBox.widthEm,
            hitboxHeightEm: textBox.heightEm,
            hitboxDepthEm: textBox.depthEm,
            span: node.span,
          ),
          textBox,
        ],
        atomClass: TexMathAtomClass.ord,
        colorRole: TexMathColorRole.accent,
        inheritColor: false,
        span: node.span,
      );
    }

    final MathBox bodyBox = node.body != null
        ? _layoutNode(node.body!, state)
        : KernBox(widthEm: 0.0, span: node.span);
    final String tagText = node.isStarred ? node.label : '(${node.label})';
    final MathBox tagBox = _layoutTextNode(
      TextNode(span: node.span, text: tagText, styleCommand: 'textrm'),
      state,
    );
    return HBox(
      children: <MathBox>[
        bodyBox,
        KernBox(widthEm: 1.0 * scaleForStyle(state.style, constants)),
        AnchorBox(id: 'tag:${node.label}', label: node.label, span: node.span),
        tagBox,
      ],
      atomClass: TexMathAtomClass.ord,
      span: node.span,
    );
  }

  bool _isBarAccent(AccentNode node) =>
      node.accent == '\u2015' ||
      node.accent == '\u203E' ||
      node.accent == 'overline' ||
      node.accent == 'underline';

  bool _isHorizontalLimiterAccent(MathNode node) {
    if (node is AccentNode && node.accent.isNotEmpty) {
      return isHorizontalBraceCodePoint(firstCodePointOr(node.accent, 0));
    }
    if (node is MathGroupNode &&
        node.role == null &&
        !node.isExplicitGroup &&
        node.children.length == 1) {
      return _isHorizontalLimiterAccent(node.children.first);
    }
    return false;
  }

  OperatorNode? _extractCoreOperator(MathNode node) {
    if (node is OperatorNode) {
      return node;
    }
    if (node is MathGroupNode &&
        node.role == null &&
        !node.isExplicitGroup &&
        node.children.length == 1) {
      return _extractCoreOperator(node.children.first);
    }
    return null;
  }

  bool _isLargeOperator(OperatorNode op) {
    if (op.isLarge) {
      return true;
    }
    final MathNode? body = op.body;
    final OperatorNode? inner = body == null
        ? null
        : _extractCoreOperator(body);
    return inner != null && _isLargeOperator(inner);
  }

  bool _isEmptyNode(MathNode node) {
    return node is MathGroupNode && node.children.isEmpty;
  }

  GlyphBox? _trailingGlyph(MathBox box) {
    switch (box) {
      case GlyphBox():
        return box;
      case HBox(:final List<MathBox> children):
        for (int i = children.length - 1; i >= 0; i--) {
          final GlyphBox? g = _trailingGlyph(children[i]);
          if (g != null) {
            return g;
          }
        }
        return null;
      case VBox(:final List<VBoxChild> placements):
        return placements.isNotEmpty
            ? _trailingGlyph(placements.first.box)
            : null;
      case RuleBox():
      case TextBox():
      case KernBox():
      case AnchorBox():
        return null;
    }
  }

  GlyphBox? _leadingGlyph(MathBox box) {
    switch (box) {
      case GlyphBox():
        return box;
      case HBox(:final List<MathBox> children):
        for (final MathBox c in children) {
          final GlyphBox? g = _leadingGlyph(c);
          if (g != null) {
            return g;
          }
        }
        return null;
      case VBox(:final List<VBoxChild> placements):
        return placements.isNotEmpty
            ? _leadingGlyph(placements.first.box)
            : null;
      case RuleBox():
      case TextBox():
      case KernBox():
      case AnchorBox():
        return null;
    }
  }

  double get _exFactor {
    final int? xh = font.xHeight;
    return (xh != null && xh > 0)
        ? xh / upem
        : LayoutDefaults.fallbackXHeightEm;
  }

  int? _extractEncloseColorArgb(String? styleAttr) {
    if (styleAttr == null || styleAttr.isEmpty) {
      return null;
    }
    final RegExpMatch? m = _encloseColorPattern.firstMatch(styleAttr);
    if (m == null) {
      return null;
    }
    return resolveColorSpecArgb(m.group(1));
  }
}

final RegExp _whitespacePattern = RegExp(r'\s+');
final RegExp _notationSeparatorPattern = RegExp(r'[\s,]+');
final RegExp _encloseColorPattern = RegExp(
  r'(?:mathcolor|color)\s*[:=]\s*"?([^";\s]+)"?',
  caseSensitive: false,
);
final RegExp _cssImportantSuffixPattern = RegExp(
  r'\s*!important\s*$',
  caseSensitive: false,
);

({int? fgArgb, int? bgArgb}) _parseCssStyleColors(String rawStyle) {
  int? fgArgb;
  int? bgArgb;
  for (final String decl in rawStyle.split(';')) {
    final int colon = decl.indexOf(':');
    if (colon <= 0) {
      continue;
    }
    final String key = decl.substring(0, colon).trim().toLowerCase();
    final String val = decl
        .substring(colon + 1)
        .replaceFirst(_cssImportantSuffixPattern, '')
        .trim();
    if (val.isEmpty) {
      continue;
    }
    if (key == 'color') {
      fgArgb = resolveColorSpecArgb(val) ?? fgArgb;
    } else if (key == 'background-color' || key == 'background') {
      bgArgb = resolveColorSpecArgb(val) ?? bgArgb;
    }
  }
  return (fgArgb: fgArgb, bgArgb: bgArgb);
}

bool _startsWithAsciiDigit(String s) {
  if (s.isEmpty) {
    return false;
  }
  final int c = s.codeUnitAt(0);
  return c >= 0x30 && c <= 0x39;
}
