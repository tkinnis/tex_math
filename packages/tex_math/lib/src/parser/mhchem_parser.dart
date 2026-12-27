/// Pure-Dart translator for `mhchem` `\ce{...}` chemical equations and
/// `\pu{...}` physical unit expressions into standard TeX math syntax.
library;

import '../error.dart';
import '../options.dart';
import '../source_span.dart';

/// Name of the command that sets its two arguments as a fraction, in text size
/// in display style and in the size of its surroundings elsewhere.
///
/// Only the output of [translateMhchemToTex] may use it and
/// [mhchemLeftScripts]. Each takes its operands once, where mhchem's own TeX
/// repeats them, so that the output grows with the input and not with a power
/// of its nesting.
const String mhchemTextFraction = 'mhchemtextfraction';

/// Name of the command that takes a base, a superscript and a subscript, and
/// sets the scripts so that both end where the next symbol begins.
const String mhchemLeftScripts = 'mhchemleftscripts';

/// Converts the body of `\ce{...}` or `\pu{...}` into TeX math source while
/// enforcing [maxNestingDepth]. Errors carry [span].
String translateMhchemToTex(
  String input, {
  required bool isPhysicalUnits,
  int maxNestingDepth = TexMathBudgets.defaultMaxNestingDepth,
  SourceSpan? span,
}) {
  final _Nesting nesting = _Nesting(maxNestingDepth, span);
  final String normalized = _normalizeMhchemInput(input);
  return isPhysicalUnits
      ? _translateQuantity(normalized, nesting)
      : _FormulaTranslator(normalized, nesting).translate();
}

/// Depth of the chemistry or unit groups around the text being translated.
final class _Nesting {
  _Nesting(this.limit, this.span);

  final int limit;

  /// Where the command being translated stands, for errors.
  final SourceSpan? span;

  int _depth = 0;

  T enter<T>(T Function() body) {
    _depth++;
    if (_depth > limit) {
      throw TexMathBudgetError(
        'mhchem group nesting depth $_depth exceeds maxNestingDepth ($limit).',
        budgetName: 'maxNestingDepth',
        limit: limit,
        actual: _depth,
        span: span,
      );
    }
    try {
      return body();
    } finally {
      _depth--;
    }
  }
}

final RegExp _dashPattern = RegExp('[\u2212\u2013\u2014]');

final RegExp _lineBreakPattern = RegExp('[\n\r\u2028\u2029]');

String _normalizeMhchemInput(String input) => input
    .replaceAll(_lineBreakPattern, ' ')
    .replaceAll(_dashPattern, '-')
    .replaceAll('\u2026', '...');

/// An empty box as tall as a letter, so that a script beside it stands at the
/// same height whatever the symbol before it is.
const String _scriptBase = r'{\vphantom{A}}';

String _superscript(String content) => '$_scriptBase^{$content}';

String _subscript(String content) => '${_scriptBase}_{\\smash[t]{$content}}';

String _textFraction(String numerator, String denominator) =>
    '\\$mhchemTextFraction{$numerator}{$denominator}';

// ---------------------------------------------------------------------------
// Chemical formulas
// ---------------------------------------------------------------------------

const String _greekNames =
    'alpha|beta|gamma|delta|epsilon|zeta|eta|theta|iota|kappa|lambda|mu|nu|xi|'
    'omicron|pi|rho|sigma|tau|upsilon|phi|chi|psi|omega|'
    'Gamma|Delta|Theta|Lambda|Xi|Pi|Sigma|Upsilon|Phi|Psi|Omega';
const String _greekLetters = '\u0391-\u03A9\u03B1-\u03C9\u00B5';
const String _greekCommand =
    '\\\\(?:$_greekNames)(?![a-zA-Z])(?:\\{\\}|[ \\t]+)?';

/// Letters of element symbols, groups and words, with Greek letters by name
/// or as characters.
final RegExp _symbolPattern = RegExp(
  '(?:[A-Za-z?@$_greekLetters]|$_greekCommand)+',
);
final RegExp _greekCommandPattern = RegExp(_greekCommand);
final RegExp _greekSymbolPattern = RegExp(
  '^(?:[$_greekLetters]|$_greekCommand)\$',
);

/// Abbreviations whose lower-case first letter is not a variable amount.
final RegExp _abbreviationPattern = RegExp(
  r'(?:pH|pOH|pC|pK|iPr|iBu)(?![a-zA-Z])',
);

/// A number, a fraction or a single variable in front of a symbol.
final RegExp _amountPattern = RegExp(
  r'(?:\([+-]?\d+/\d+\)|(?:\d+|\$[a-z]\$|[a-z])/\d+|\d+[.,]\d+|\.\d+|\d+)'
  r'(?:[a-z](?=\s*[A-Z])|\$[a-z]\$)?'
  r'|\$[a-z]\$|[a-z](?=\s*[A-Z])',
);
final RegExp _orbitalPattern = RegExp(r'\d[spdfgh](?![a-zA-Z])(?!\s*[A-Z])');
final RegExp _amountFractionPattern = RegExp(
  r'^(\d+|\$[a-z]\$|[a-z])/(\d+)(.*)$',
);

/// A one-letter prefix such as the `n-` of `n-Pr`, which is set in italics.
final RegExp _prefixPattern = RegExp(r'([a-z])-(?=[a-zA-Z])');

final RegExp _bareSuperscriptPattern = RegExp(
  r"\d+[+-]+|\d+|[a-z][+-]+|[.*](?:[+-]+)?|[+-]+|'+|[^\s{}\\]",
);
final RegExp _bareSubscriptPattern = RegExp(r'[+-]?\d+|[^\s{}\\]');

/// A state of aggregation such as `(aq)`, `(g)` or `($c$)`.
final RegExp _phasePattern = RegExp(
  r'\(((?:\\ca\s*)?(?:[a-z]{1,3}|\$[^$]*\$)(?:,(?:[^()$]|\$[^$]*\$)*)?)\)',
);
final RegExp _phasePiecePattern = RegExp(
  r'\\ca\s*|\$([^$]*)\$|[a-z]+|.',
  dotAll: true,
);

final RegExp _openDelimiterPattern = RegExp(
  r'\\left(?![a-zA-Z])\s*(?:\\[a-zA-Z]+|\\.|.)|\\\{|[(\[]',
);
final RegExp _closeDelimiterPattern = RegExp(
  r'\\right(?![a-zA-Z])\s*(?:\\[a-zA-Z]+|\\.|.)|\\\}|[)\]]',
);

/// Operators with space on both sides, when space or the start of the formula
/// comes before them.
final RegExp _spacedOperatorPattern = RegExp(
  r'(?:(\\pm|\\approx)|\$(\\pm|\\approx)\$|\+-)(?=\s|$|\{\}\S)(?:\{\})?',
);

final RegExp _digitsPattern = RegExp(r'\d+');
final RegExp _signsPattern = RegExp('[+-]+');
final RegExp _plusSignsPattern = RegExp(r'\++');
final RegExp _lowerCaseSymbolPattern = RegExp(r'^\\mathrm\{[a-z]\}$');
final RegExp _oxidationPattern = RegExp(r'^[+-]?[IVX]+$');

/// The parts of a script in braces: mathematics, a command, a decimal number,
/// a whole number, letters, or any other character.
///
/// A whole number is one part, since every digit read on its own would scan
/// the digits after it again for a decimal mark.
final RegExp _scriptPiecePattern = RegExp(
  r'\$([^$]*)\$|(\\)|(\d+[.,]\d+)|\d+|([A-Za-z]+)|.',
  dotAll: true,
);

/// A subscript that is a fraction as a whole, with a sign before it or a
/// variable after it. A slash anywhere else in a script stands on the line.
final RegExp _subscriptFractionPattern = RegExp(
  r'^([+-]?)(\d+|\$[a-z]\$|[a-z])/(\d+)(\$[a-z]\$|[a-z])?$',
);

/// A script whose lower-case letters are variables: each stands apart from the
/// next one, with nothing but digits, signs, commas, points and parentheses
/// around them. Letters of any other script are names, as in `n/2` or `(n)`.
final RegExp _scriptFormulaPattern = RegExp(
  r'^(?!\([a-z]+\)$)[0-9 +\-,.()]*[a-z](?:[0-9 +\-,.()]+[a-z])*[0-9 +\-,.()]*$',
);

/// The name of a shell or an element before a comma in a subscript, which is
/// apart from the formula that may follow it.
final RegExp _scriptNamePattern = RegExp(r'(?:[A-Z][a-z]{0,2}|i)(?=,)');

/// What may stand after a state of aggregation at the end of a phrase.
final RegExp _phaseEndPattern = RegExp(r'$|[\s,;)\]}]');

/// The parts of a group in braces: mathematics, a Greek letter, any other
/// command, or text.
final RegExp _groupPiecePattern = RegExp(
  '\\\$([^\$]*)\\\$|($_greekCommand)|(\\\\)|[^\\\\\$]+',
);

const (String, String) _toRight = (r'\longrightarrow', r'\xrightarrow');
const (String, String) _equilibrium = (
  r'\mhchemlongrightleftharpoons',
  r'\mhchemxrightleftharpoons',
);

/// Each arrow with its command without labels and its command with them. A
/// longer arrow comes before one it starts with.
const Map<String, (String, String)> _reactionArrows =
    <String, (String, String)>{
      '<=>>': (r'\mhchemlongRightleftharpoons', r'\mhchemxRightleftharpoons'),
      '<<=>': (r'\mhchemlongLeftrightharpoons', r'\mhchemxLeftrightharpoons'),
      '<-->': (r'\mhchemlongleftrightarrows', r'\mhchemxleftrightarrows'),
      '<->': (r'\longleftrightarrow', r'\xleftrightarrow'),
      '<=>': _equilibrium,
      '->': _toRight,
      '<-': (r'\longleftarrow', r'\xleftarrow'),
      '\u2192': _toRight,
      '\u27F6': _toRight,
      '\u21CC': _equilibrium,
    };

/// What stands just before the reading position.
enum _Before {
  /// The start of the formula, or an operator, arrow or separator that brings
  /// its own space.
  boundary,

  /// An opening delimiter.
  opening,

  /// Anything else.
  content,
}

/// An amount and a symbol with its scripts, held until what follows them is
/// known.
final class _Term {
  String? amount;
  bool isAmountSpaced = false;
  String? leftSuperscript;
  String? leftSubscript;
  String symbol = '';
  StringBuffer? superscript;
  String? subscript;

  /// The symbol is a Greek letter, mathematics or an orbital, whose hyphen
  /// joins it to a name.
  bool isLocant = false;
  bool isOrbital = false;

  /// The superscript was read first, so both scripts stand above each other.
  bool isStacked = false;
  bool isOxidationState = false;
  bool isBracedSuperscript = false;

  bool get isEmpty => amount == null && symbol.isEmpty && !hasScripts;

  bool get hasScripts => superscript != null || subscript != null;

  /// Only an amount has been read, so a space belongs to it.
  bool get isBareAmount => amount != null && symbol.isEmpty && !hasScripts;
}

final class _FormulaTranslator {
  _FormulaTranslator(this._source, this._nesting)
    : _brackets = _Brackets(_source);

  final String _source;
  final _Brackets _brackets;
  final _Nesting _nesting;
  final StringBuffer _out = StringBuffer();
  int _pos = 0;
  _Term _term = _Term();
  _Before _before = _Before.boundary;

  /// A space was read that is written unless what follows brings its own.
  bool _hasGap = false;

  /// The last thing written is a term, and not a bond or a delimiter.
  bool _isAfterTerm = false;

  /// Alignment tabs and line breaks belong to the surrounding environment, so
  /// a formula with one is not a group.
  bool _hasAlignment = false;

  bool get _atEnd => _pos >= _source.length;

  /// Whether space or a boundary stands before the reading position.
  bool get _isApart => _term.isEmpty
      ? _hasGap || _before == _Before.boundary
      : _term.isAmountSpaced;

  /// Whether a sign at the reading position belongs to the amount after it.
  bool get _isBeforeAmount =>
      _term.isEmpty && !_hasGap && _before != _Before.content;

  String translate() {
    final String tex = _translateBody();
    return _hasAlignment || tex.isEmpty ? tex : '{$tex}';
  }

  String _translateBody() {
    while (!_atEnd) {
      _readNext();
    }
    _endTerm();
    return _out.toString();
  }

  /// Translates chemistry inside an arrow label or a command argument.
  String _formula(String source) => _nesting.enter(
    () => _FormulaTranslator(source.trim(), _nesting)._translateBody(),
  );

  void _readNext() {
    if (_isSpace(_source.codeUnitAt(_pos))) {
      _readSpace();
      return;
    }
    final bool isRead =
        _readArrow() ||
        _readGasOrPrecipitate() ||
        _readSpacedOperator() ||
        _readPhase() ||
        _readAmount() ||
        _readScript() ||
        _readOperatorOrBond() ||
        _readSeparator() ||
        _readSymbol() ||
        _readDelimiter() ||
        _readMath() ||
        _readGroup() ||
        _readCommand();
    if (!isRead) {
      _readOther();
    }
  }

  // Writing -----------------------------------------------------------------

  void _writeGap() {
    if (_hasGap) {
      _out.write('~');
      _hasGap = false;
    }
  }

  /// Writes [tex] after the current term, with the space that was read before
  /// it. An amount is set apart from it when [isCounted].
  void _writeContent(String tex, {bool isCounted = true}) {
    _endTerm(isCounted: isCounted);
    _writeGap();
    _out.write(tex);
    _before = _Before.content;
    _isAfterTerm = false;
  }

  /// Writes [tex], which replaces the space around it.
  void _writeBoundary(String tex) {
    _endTerm();
    _hasGap = false;
    _out.write(tex);
    _before = _Before.boundary;
    _isAfterTerm = false;
  }

  /// Writes the current term. [isCounted] tells that its amount counts what
  /// is written next.
  void _endTerm({bool isCounted = false}) {
    final _Term term = _term;
    if (term.isEmpty) {
      return;
    }
    _term = _Term();
    final bool isBeside = _isAfterTerm && !_hasGap;
    _isAfterTerm = true;
    _writeGap();
    if (term.amount case final String amount) {
      final bool isMultiplier =
          term.symbol.isNotEmpty || (isCounted && !term.hasScripts);
      _out.write(_formatAmount(amount, isMultiplier: isMultiplier));
      if (isMultiplier && !term.isOrbital) {
        _out.write(r'\,');
      }
    }
    if (term.leftSuperscript != null || term.leftSubscript != null) {
      if (isBeside) {
        _out.write(r'\mkern2mu');
      }
      _out.write(
        '\\$mhchemLeftScripts$_scriptBase'
        '{${term.leftSuperscript ?? ''}}{${term.leftSubscript ?? ''}}',
      );
    }
    _out.write(term.symbol);
    _writeScripts(term);
    _before = _Before.content;
  }

  void _writeScripts(_Term term) {
    final String? superscript = term.superscript?.toString();
    final String? subscript = term.subscript;
    if (superscript != null && subscript != null && term.isStacked) {
      _out.write('$_scriptBase^{$superscript}_{\\smash[t]{$subscript}}');
      return;
    }
    if (superscript != null && term.isOxidationState) {
      _out.write(_superscript(superscript));
    }
    if (subscript != null) {
      _out.write(_subscript(subscript));
    }
    if (superscript != null && !term.isOxidationState) {
      _out.write(_superscript(superscript));
    }
  }

  /// The comma of an amount that multiplies something is a decimal comma,
  /// which has no space after it.
  static String _formatAmount(String amount, {required bool isMultiplier}) {
    final bool isSigned = amount.startsWith('+') || amount.startsWith('-');
    String text = isSigned ? amount.substring(1) : amount;
    final RegExpMatch? fraction = _amountFractionPattern.firstMatch(text);
    if (fraction != null) {
      text =
          _textFraction(fraction.group(1)!, fraction.group(2)!) +
          fraction.group(3)!;
    }
    text = text.replaceAll(r'$', '');
    if (isMultiplier) {
      text = text.replaceAll(',', '{,}');
    }
    return isSigned ? '{${amount[0]}$text}' : text;
  }

  // Reading -----------------------------------------------------------------

  Match? _match(RegExp pattern, [int offset = 0]) =>
      pattern.matchAsPrefix(_source, _pos + offset);

  bool _isBreakAt(int index, [String breaks = '']) =>
      index >= _source.length ||
      _isSpace(_source.codeUnitAt(index)) ||
      breaks.contains(_source[index]);

  /// Reads `{...}` and returns what is inside.
  String _readBraces() {
    final int close = _findMatchingBrace(_source, _pos);
    final String content = _source.substring(_pos + 1, close);
    _pos = close < _source.length ? close + 1 : close;
    return content;
  }

  /// Reads `$...$` and returns the mathematics inside.
  String _readDollars() {
    final int close = _closingDollar(_source, _pos, _nesting.span);
    final String content = _source.substring(_pos + 1, close);
    _pos = close + 1;
    return content;
  }

  void _skipSpace() {
    while (!_atEnd && _isSpace(_source.codeUnitAt(_pos))) {
      _pos++;
    }
  }

  void _readSpace() {
    _skipSpace();
    if (_term.isBareAmount) {
      _term.isAmountSpaced = true;
      return;
    }
    if (_term.amount == null &&
        _term.symbol.isEmpty &&
        _term.hasScripts &&
        (_hasGap || _before != _Before.content)) {
      // The scripts belong to the symbol after the space.
      return;
    }
    _endTerm();
    _hasGap = _hasGap || _before != _Before.boundary;
  }

  bool _readArrow() {
    for (final MapEntry<String, (String, String)> arrow
        in _reactionArrows.entries) {
      if (!_source.startsWith(arrow.key, _pos)) {
        continue;
      }
      _pos += arrow.key.length;
      final String above = _readArrowLabel();
      final String below = _readArrowLabel();
      final (String plain, String labelled) = arrow.value;
      final String tex = above.isEmpty && below.isEmpty
          ? plain
          : '$labelled'
                '${below.isEmpty ? '' : '[{$below}]'}{$above}';
      _writeBoundary(' {}\\mathrel{$tex}{} ');
      return true;
    }
    return false;
  }

  /// Reads `[...]` or `C[...]` with chemistry, `T[...]` with text or `M[...]`
  /// with mathematics.
  String _readArrowLabel() {
    if (_atEnd) {
      return '';
    }
    final String kind = 'TMC'.contains(_source[_pos]) ? _source[_pos] : '';
    final int open = _pos + kind.length;
    if (!_source.startsWith('[', open)) {
      return '';
    }
    final int close = _brackets.closeOf(open);
    if (close >= _source.length) {
      return '';
    }
    _pos = close + 1;
    final String label = _source.substring(open + 1, close);
    return switch (kind) {
      _ when label.trim().isEmpty => '',
      'T' => '\\text{$label}',
      'M' => '$label ',
      _ => _formula(label),
    };
  }

  bool _readGasOrPrecipitate() {
    if (!_isApart || !_term.isEmpty) {
      return false;
    }
    for (final (String mark, String arrow) in const <(String, String)>[
      ('(v)', r'\downarrow'),
      ('(^)', r'\uparrow'),
      ('v', r'\downarrow'),
      ('^', r'\uparrow'),
    ]) {
      if (_source.startsWith(mark, _pos) && _isBreakAt(_pos + mark.length)) {
        _pos += mark.length;
        _hasGap = false;
        _out.write(' $arrow{} ');
        _before = _Before.content;
        return true;
      }
    }
    return false;
  }

  bool _readSpacedOperator() {
    final Match? match = _isApart ? _match(_spacedOperatorPattern) : null;
    if (match == null) {
      return false;
    }
    _pos = match.end;
    _writeBoundary(' {}${match.group(1) ?? match.group(2) ?? r'\pm'}{} ');
    return true;
  }

  Match? _matchPhase() {
    final Match? match = _match(_phasePattern);
    return match != null && _isBreakAt(match.end, ',;)]}') ? match : null;
  }

  bool _readPhase() {
    final Match? match = _matchPhase();
    if (match == null) {
      return false;
    }
    _pos = match.end;
    _endTerm();
    _hasGap = false;
    _writeContent('\\mskip2mu ${_phase(match.group(1)!)}');
    return true;
  }

  static String _phase(String content) {
    final StringBuffer out = StringBuffer('(');
    for (final RegExpMatch piece in _phasePiecePattern.allMatches(content)) {
      final String text = piece.group(0)!;
      if (piece.group(1) case final String math) {
        out.write('$math ');
      } else if (text.startsWith(r'\ca')) {
        out.write(r'{\sim}');
      } else if (_isAsciiAlpha(text.codeUnitAt(0))) {
        out.write('\\mathrm{$text}');
      } else {
        out.write(text);
      }
    }
    out.write(')');
    return out.toString();
  }

  /// Reads digits that count the atoms of the symbol before them, or what
  /// stands in front of a symbol: an amount, a prefix or a shell number.
  bool _readAmount() {
    if (!_term.isEmpty) {
      final Match? count = _match(_digitsPattern);
      if (count == null) {
        return false;
      }
      if (_term.symbol.isNotEmpty && _term.subscript == null) {
        _pos = count.end;
        _addSubscript(count.group(0)!);
        return true;
      }
      if (_term.isBareAmount) {
        // `$x$ 2` sets two amounts beside each other.
        final bool isSpaced = _term.isAmountSpaced;
        _endTerm();
        _hasGap = isSpaced;
      } else {
        _endTerm();
      }
    }
    if (_match(_abbreviationPattern) != null) {
      return false;
    }
    final Match? prefix = _match(_prefixPattern);
    if (prefix != null) {
      _pos = prefix.end;
      _writeContent('${prefix.group(1)} \\text{-}');
      return true;
    }
    final Match? orbital = _match(_orbitalPattern);
    if (orbital != null) {
      _pos = orbital.end;
      _term
        ..amount = orbital.group(0)![0]
        ..symbol = '\\mathrm{${orbital.group(0)![1]}}'
        ..isLocant = true
        ..isOrbital = true;
      return true;
    }
    final bool isSigned =
        _isBeforeAmount && (_source[_pos] == '+' || _source[_pos] == '-');
    final Match? amount = _match(_amountPattern, isSigned ? 1 : 0);
    if (amount == null) {
      return false;
    }
    _term.amount = _source.substring(_pos, amount.end);
    _pos = amount.end;
    return true;
  }

  bool _readScript() {
    final String mark = _source[_pos];
    if (mark == "'") {
      _pos++;
      _addSuperscript(r'\prime ');
      return true;
    }
    if (mark != '^' && mark != '_') {
      return false;
    }
    _pos++;
    if (_isBreakAt(_pos)) {
      return true;
    }
    final bool isSuperscript = mark == '^';
    switch (_source[_pos]) {
      case '{':
        final String content = _readBraces();
        if (content.trim().isEmpty) {
          _endTerm();
        } else {
          _addScript(content, isSuperscript: isSuperscript);
        }
      case r'$':
        final String math = '${_readDollars()} ';
        if (isSuperscript) {
          _addSuperscript(math + _readSigns());
        } else {
          _addSubscript(math);
        }
      case r'\':
        final int end = _argumentsEnd(_brackets, _commandEnd(_source, _pos));
        final String command = _source.substring(_pos, end);
        _pos = end;
        _addScript(
          isSuperscript ? command + _readSigns() : command,
          isSuperscript: isSuperscript,
        );
      default:
        if (isSuperscript) {
          _readBareSuperscript();
        } else if (_match(_bareSubscriptPattern) case final Match index) {
          _pos = index.end;
          _addScript(index.group(0)!, isSuperscript: false);
        }
    }
    return true;
  }

  String _readSigns() {
    final Match? signs = _match(_signsPattern);
    if (signs == null) {
      return '';
    }
    _pos = signs.end;
    return signs.group(0)!;
  }

  void _readBareSuperscript() {
    final Match? match = _match(_bareSuperscriptPattern);
    if (match == null) {
      return;
    }
    final Match? digits = _match(_digitsPattern);
    int end = match.end;
    if (digits != null && _term.isLocant && !_isBreakAt(end, ',;)]}/')) {
      // The hyphen after a hapticity or an occupied shell is not a charge.
      end = digits.end;
    }
    if (digits != null &&
        digits.end == end &&
        (_term.symbol.isNotEmpty || _term.isBareAmount) &&
        !_term.isAmountSpaced &&
        _symbolPattern.matchAsPrefix(_source, end) != null) {
      // The mass number of the symbol after it.
      _endTerm();
    }
    final String content = _source.substring(_pos, end);
    _pos = end;
    _addScript(content, isSuperscript: true, isBraced: false);
  }

  void _addScript(
    String content, {
    required bool isSuperscript,
    bool isBraced = true,
  }) {
    if (isSuperscript) {
      final bool isOxidationState = _oxidationPattern.hasMatch(content);
      _addSuperscript(
        isOxidationState
            ? '\\mathrm{$content}'
            : _script(content, isSuperscript: true),
        isBraced: isBraced,
        isOxidationState: isOxidationState,
      );
      return;
    }
    final Match? phase = _phasePattern.matchAsPrefix(content);
    if (phase != null && phase.end == content.length) {
      if (_term.superscript != null) {
        _endTerm();
      }
      _addSubscript('\\mskip1mu ${_phase(phase.group(1)!)}');
      return;
    }
    final RegExpMatch? fraction = _subscriptFractionPattern.firstMatch(content);
    if (fraction != null) {
      final String tex = _textFraction(fraction.group(2)!, fraction.group(3)!);
      final String variable = fraction.group(4) ?? '';
      _addSubscript('${fraction.group(1)}$tex$variable'.replaceAll(r'$', ''));
      return;
    }
    _addSubscript(_script(content, isSuperscript: false));
  }

  void _addSuperscript(
    String tex, {
    bool isBraced = true,
    bool isOxidationState = false,
  }) {
    if (_term.isOxidationState || _term.isStacked) {
      _endTerm();
    }
    (_term.superscript ??= StringBuffer()).write(tex);
    _term
      ..isBracedSuperscript = isBraced
      ..isOxidationState = isOxidationState;
  }

  void _addSubscript(String tex) {
    if (_term.subscript != null) {
      _endTerm();
    }
    _term
      ..isStacked =
          _term.superscript != null &&
          !_term.isOxidationState &&
          !(_term.symbol.isEmpty && _term.amount == null)
      ..subscript = tex;
  }

  /// Translates the content of a script, where the letters of a formula are
  /// variables, a dot in a superscript is a radical and `x` there is a neutral
  /// charge.
  String _script(String content, {required bool isSuperscript}) {
    final StringBuffer out = StringBuffer();
    final _Brackets brackets = _Brackets(content);
    final String name = isSuperscript
        ? ''
        : _scriptNamePattern.matchAsPrefix(content)?.group(0) ?? '';
    final bool isFormula =
        content != (isSuperscript ? 'x' : 'i') &&
        _scriptFormulaPattern.hasMatch(content.substring(name.length));
    int i = 0;
    while (i < content.length) {
      if (!isSuperscript && content.codeUnitAt(i) == 0x28) {
        final Match? phase = _phasePattern.matchAsPrefix(content, i);
        if (phase != null &&
            _phaseEndPattern.matchAsPrefix(content, phase.end) != null) {
          out.write('\\mskip1mu ${_phase(phase.group(1)!)}');
          i = phase.end;
          continue;
        }
      }
      final Match piece = _scriptPiecePattern.matchAsPrefix(content, i)!;
      final String text = piece.group(0)!;
      i = piece.end;
      if (piece.group(1) case final String math) {
        out.write('$math ');
      } else if (piece.group(2) != null) {
        final (:String tex, :int end) = _scriptCommand(brackets, piece.start);
        out.write(tex);
        i = end;
      } else if (piece.group(3) case final String number) {
        out.write(number.replaceAll(',', '{,}'));
      } else if (piece.group(4) case final String letters) {
        out.write(
          _scriptLetters(
            letters,
            isVariable: isFormula && piece.start >= name.length,
            isSuperscript: isSuperscript,
          ),
        );
      } else {
        switch (text) {
          case ',':
            out.write(r'{,}\mkern1mu ');
          case '.' when isSuperscript:
            out.write(r'\mkern1mu \bullet\mkern1mu ');
          case "'" when isSuperscript:
            out.write(r'\prime ');
          case '{':
            final int close = _findMatchingBrace(content, piece.start);
            final String group = content.substring(i, close);
            out.write(_nesting.enter(() => _groupText(group)));
            i = close < content.length ? close + 1 : close;
          default:
            out.write(text);
        }
      }
    }
    return out.toString();
  }

  static String _scriptLetters(
    String letters, {
    required bool isVariable,
    required bool isSuperscript,
  }) {
    if (isVariable) {
      return '$letters ';
    }
    int signs = 0;
    while (isSuperscript &&
        signs < letters.length &&
        letters.codeUnitAt(signs) == 0x78) {
      signs++;
    }
    final String names = letters.substring(signs);
    return r'{\times}' * signs + (names.isEmpty ? '' : '\\mathrm{$names}');
  }

  ({String tex, int end}) _scriptCommand(_Brackets brackets, int start) {
    final String content = brackets.source;
    final Match? greek = _greekCommandPattern.matchAsPrefix(content, start);
    if (greek != null) {
      return (tex: '\\mathrm{${greek.group(0)}}', end: greek.end);
    }
    final int nameEnd = _commandEnd(content, start);
    final int end = _argumentsEnd(brackets, nameEnd);
    final String command = content.substring(start, end);
    if (command.startsWith(r'\ce{') && command.endsWith('}')) {
      return (
        tex: _formula(command.substring(4, command.length - 1)),
        end: end,
      );
    }
    return (tex: _separated(command, nameEnd - start), end: end);
  }

  /// Keeps a command name without arguments apart from letters after it.
  static String _separated(String command, int nameLength) =>
      command.length == nameLength && _isAsciiAlpha(command.codeUnits.last)
      ? '$command '
      : command;

  bool _readOperatorOrBond() {
    final String mark = _source[_pos];
    if (!'+-=#<>'.contains(mark)) {
      return false;
    }
    if (mark == '#') {
      _pos++;
      _writeContent(r'{\equiv}');
      return true;
    }
    final bool isOnSymbol = _term.symbol.isNotEmpty || _term.hasScripts;
    if (mark == '+') {
      _readPlus(isOnSymbol: isOnSymbol);
    } else if (mark == '-') {
      _readMinus(isOnSymbol: isOnSymbol);
    } else {
      _pos++;
      if (_atEnd || (_isApart && _isBreakAt(_pos))) {
        _writeBoundary(' {}$mark{} ');
      } else {
        _writeContent('{$mark}');
      }
    }
    return true;
  }

  void _readPlus({required bool isOnSymbol}) {
    if (isOnSymbol) {
      final int signsEnd = _match(_signsPattern)!.end;
      final int end = _isBreakAt(signsEnd, ',;)]}/')
          ? signsEnd
          : _match(_plusSignsPattern)!.end;
      final String charge = _source.substring(_pos, end);
      _pos = end;
      _addSuperscript(charge);
      return;
    }
    _pos++;
    if (_isBeforeAmount && (_atEnd || !_isBreakAt(_pos))) {
      _term.amount = '+';
    } else {
      _writeBoundary(' {}+{} ');
    }
  }

  /// Writes a charge, the hyphen of a name, a minus sign or a single bond.
  void _readMinus({required bool isOnSymbol}) {
    _pos++;
    final bool isBeforeDigit = _match(_digitsPattern) != null;
    final bool isBeforeLetter = _match(_symbolPattern) != null;
    if (isOnSymbol) {
      if (_isBreakAt(_pos, ',;]}/') || _matchPhase() != null) {
        _addSuperscript('-');
        return;
      }
      final bool isAfterLocant =
          _term.isLocant &&
          !_term.isBracedSuperscript &&
          (isBeforeDigit || isBeforeLetter);
      final bool isAfterPrefix =
          _term.amount != null &&
          !_term.hasScripts &&
          _lowerCaseSymbolPattern.hasMatch(_term.symbol) &&
          isBeforeLetter;
      final bool isHyphen =
          isAfterLocant ||
          isAfterPrefix ||
          (isBeforeDigit && !_term.hasScripts);
      _writeContent(isHyphen ? r'\text{-}' : '{-}');
      return;
    }
    if (_term.isBareAmount && !_term.isAmountSpaced) {
      if (isBeforeLetter) {
        _writeContent(r'\text{-}', isCounted: false);
      } else {
        _writeBoundary(' {}-{} ');
      }
      return;
    }
    final bool isOperator =
        (_atEnd && !_isBeforeOpening) ||
        (_isApart && _isBreakAt(_pos)) ||
        (_hasGap && isBeforeDigit);
    if (isOperator) {
      _writeBoundary(' {}-{} ');
    } else {
      _writeContent('{-}');
    }
  }

  bool get _isBeforeOpening => _before == _Before.opening;

  bool _readSeparator() {
    final String mark = _source[_pos];
    if (mark == ',' || mark == ';') {
      _pos++;
      final int width = !_atEnd && _isBreakAt(_pos) ? 6 : 3;
      _writeBoundary('{$mark}\\mkern${width}mu ');
      return true;
    }
    if (_source.startsWith('...', _pos)) {
      _pos += 3;
      final bool isBond = _term.symbol.isNotEmpty || _term.hasScripts;
      _writeContent(isBond ? r'{{\cdot}{\cdot}{\cdot}}' : r'\ldots ');
      return true;
    }
    if ('.*\u00B7\u2022'.contains(mark)) {
      _pos++;
      _writeBoundary(r'\,{\cdot}\,');
      return true;
    }
    final bool isTab = mark == '&';
    if (isTab || _source.startsWith(r'\\', _pos)) {
      _pos += isTab ? 1 : 2;
      _hasAlignment = true;
      _writeBoundary(isTab ? '& ' : r'\\ ');
      return true;
    }
    return false;
  }

  bool _readSymbol() {
    final Match? match = _match(_symbolPattern);
    if (match == null) {
      return false;
    }
    if (_term.hasScripts &&
        _term.symbol.isEmpty &&
        (_term.amount == null || _term.isAmountSpaced)) {
      // Scripts without a symbol of their own belong to this one.
      _term = _Term()
        ..amount = _term.amount
        ..isAmountSpaced = _term.isAmountSpaced
        ..leftSuperscript = _term.superscript?.toString()
        ..leftSubscript = _term.subscript;
    } else if (!_term.isBareAmount) {
      _endTerm();
    }
    final String letters = match.group(0)!;
    _pos = match.end;
    _term
      ..symbol = '\\mathrm{$letters}'
      ..isLocant = _greekSymbolPattern.hasMatch(letters);
    return true;
  }

  /// Reads a delimiter. Scripts and charges attach to a closing one.
  bool _readDelimiter() {
    if (_match(_openDelimiterPattern) case final Match open) {
      _pos = open.end;
      _writeContent(open.group(0)!);
      _before = _Before.opening;
      return true;
    }
    if (_match(_closeDelimiterPattern) case final Match close) {
      _pos = close.end;
      _endTerm();
      _term.symbol = close.group(0)!;
      return true;
    }
    return false;
  }

  bool _readMath() {
    if (_source[_pos] != r'$') {
      return false;
    }
    final String math = _readDollars();
    if (_term.isAmountSpaced && _term.isBareAmount) {
      _term.symbol = '$math ';
    } else {
      _endTerm();
      _term.symbol = '$math ';
    }
    _term.isLocant = true;
    return true;
  }

  bool _readGroup() {
    if (_source[_pos] != '{') {
      return false;
    }
    final String content = _readBraces();
    if (content.isEmpty) {
      _endTerm();
      return true;
    }
    if (!_term.isBareAmount) {
      _endTerm();
    }
    _term.symbol = '{${_nesting.enter(() => _groupText(content))}}';
    return true;
  }

  /// The body of a group in braces, which is text and not chemistry.
  String _groupText(String content) {
    if ((content.contains('^') || content.contains('_')) &&
        !content.contains(r'\') &&
        !content.contains(r'$')) {
      return '\\mathrm{${content.replaceAll(' ', '~')}}';
    }
    final StringBuffer out = StringBuffer();
    final _Brackets brackets = _Brackets(content);
    int i = 0;
    while (i < content.length) {
      final Match? piece = _groupPiecePattern.matchAsPrefix(content, i);
      if (piece == null) {
        out.write(content.substring(i));
        break;
      }
      i = piece.end;
      if (piece.group(1) case final String math) {
        out.write('$math ');
      } else if (piece.group(2) case final String greek) {
        out.write('\\mathrm{$greek}');
      } else if (piece.group(3) != null) {
        final int nameEnd = _commandEnd(content, piece.start);
        i = _argumentsEnd(brackets, nameEnd);
        out.write(
          _separated(content.substring(piece.start, i), nameEnd - piece.start),
        );
      } else {
        out.write('\\text{${piece.group(0)}}');
      }
    }
    return out.toString();
  }

  bool _readCommand() {
    if (_source[_pos] != r'\') {
      return false;
    }
    final int start = _pos;
    final int nameEnd = _commandEnd(_source, start);
    final String name = _source.substring(start + 1, nameEnd);
    final bool hasArgument = _source.startsWith('{', nameEnd);
    _pos = nameEnd;
    switch (name) {
      case 'ca':
        _skipSpace();
        _writeContent(r'{\sim}');
      case 'bond' when hasArgument:
        _writeContent('{${_bond(_readBraces().trim(), _nesting.span)}}');
      case 'ce' when hasArgument:
        _writeContent(_formula(_readBraces()));
      case 'pu' when hasArgument:
        final String quantity = _readBraces();
        // A quantity stands against what is before it.
        _endTerm();
        _hasGap = false;
        _writeContent(
          _nesting.enter(() => _translateQuantity(quantity, _nesting)),
        );
      case 'color' when hasArgument:
        final String color = _readBraces();
        if (_source.startsWith('{', _pos)) {
          _writeContent('{\\color{$color}{${_formula(_readBraces())}}}');
        } else {
          _writeContent('\\color{$color}');
          _before = _Before.boundary;
        }
      case 'underset' || 'overset' || 'frac' when hasArgument:
        final String first = _formula(_readBraces());
        final String second = _source.startsWith('{', _pos)
            ? '{${_formula(_readBraces())}}'
            : '';
        _writeContent('\\$name{$first}$second');
      case 'underbrace' when hasArgument:
        final String body = _formula(_readBraces());
        String label = '';
        if (_source.startsWith('_{', _pos)) {
          _pos++;
          label = '_{${_formula(_readBraces())}}';
        }
        _writeContent('\\underbrace{$body}$label');
      default:
        _pos = _argumentsEnd(_brackets, nameEnd);
        final String command = _separated(
          _source.substring(start, _pos),
          nameEnd - start,
        );
        if (command.endsWith(' ') && name.trim().isNotEmpty) {
          _skipSpace();
        }
        _writeContent(command);
    }
    return true;
  }

  /// Punctuation and characters without a meaning in chemistry.
  void _readOther() {
    final String character = _source[_pos];
    _pos++;
    if (character == ':' || character.codeUnitAt(0) > 0x7F) {
      _endTerm();
      _hasGap = false;
    }
    _writeContent(character == '%' ? r'\%' : character, isCounted: false);
  }
}

const String _tripleDash = r'\tripledash ';

/// The TeX of a `\bond{...}` specification.
String _bond(String specification, SourceSpan? span) => switch (specification) {
  '-' || '1' => '-',
  '=' || '2' => '=',
  '#' || '3' => r'\equiv ',
  '~' => _tripleDash,
  '~-' => '\\rlap{\\lower.1em{-}}\\raise.1em{$_tripleDash}',
  '~--' || '~=' => '\\rlap{\\lower.2em{-}}\\rlap{\\raise.2em{$_tripleDash}}-',
  '-~-' => '\\rlap{\\lower.2em{-}}\\rlap{\\raise.2em{-}}$_tripleDash',
  '...' => r'{\cdot}{\cdot}{\cdot}',
  '....' => r'{\cdot}{\cdot}{\cdot}{\cdot}',
  '->' => r'\rightarrow ',
  '<-' => r'\leftarrow ',
  '<' => '<',
  '>' => '>',
  _ => throw TexMathSyntaxError(
    'Unknown bond type "$specification" in \\bond.',
    span: span,
  ),
};

// ---------------------------------------------------------------------------
// Physical units
// ---------------------------------------------------------------------------

const String _numberSource = r'(?:\d+(?:[.,]\d+)?|[.,]\d+)(?:\(\d+\))?';
const String _exponentSource = r'(?:([+-]?\d+)|\{([^{}\\]*)\})';

/// A value, with a power of ten after `e`, `E`, `*`, `x` or a times sign, or
/// a power of any number.
final RegExp _valuePattern = RegExp(
  '($_numberSource)'
  '(?:([eE])(?=[+-]?\\d|\\{)$_exponentSource'
  '|\\s*(\\*|x|\u00D7|\\\\times|\\\\cdot)\\s*10\\^$_exponentSource'
  '|\\^$_exponentSource)?'
  '|(?:[eE]|(?:x|\u00D7)?10\\^)(?=[+-]?\\d|\\{)$_exponentSource',
);
final RegExp _valueSignPattern = RegExp(r'\+-|\\pm(?![a-zA-Z])|[+-]');
final RegExp _comparisonPattern = RegExp(
  r'(?:([<>=])|(\\approx)|\$(\\approx)\$)\s*',
);
final RegExp _valueSeparatorPattern = RegExp(
  r'\s*(?:(\+-|\\pm(?![a-zA-Z]))|(-))\s*',
);

final RegExp _plainNumberPattern = RegExp(r'[+-]?\d+(?:[.,]\d+)?');
final RegExp _unitPowerPattern = RegExp(r'\^?([+-]?\d+)');
final RegExp _degreePattern = RegExp('(?:\u00B0|\\^o)(?=[CF](?![a-zA-Z]))');
final RegExp _unitBreakPattern = RegExp(r'\s*(//?|[.*\u00B7])\s*|\s+');

/// Translates a value and its unit.
String _translateQuantity(String input, _Nesting nesting) {
  final String source = input.trim().replaceAll('\u00B1', '+-');
  final StringBuffer out = StringBuffer();
  int i = 0;
  final Match? comparison = _comparisonPattern.matchAsPrefix(source);
  if (comparison != null) {
    i = comparison.end;
  }
  final (:String tex, :int end) = _values(source, i);
  if (tex.isEmpty) {
    i = 0;
  } else {
    if (comparison != null) {
      final String? command = comparison.group(2) ?? comparison.group(3);
      out.write(command == null ? comparison.group(1) : '$command ');
    }
    out.write(tex);
    i = end;
  }
  final String unit = source.substring(i).trim();
  if (unit.isEmpty) {
    return out.isEmpty ? '' : '{$out}';
  }
  if (tex.isNotEmpty) {
    out.write('~');
  }
  out.write(_UnitTranslator(unit, nesting).translate());
  return '{$out}';
}

/// Translates a value, a range of values or a value with its uncertainty.
({String tex, int end}) _values(String source, int start) {
  final StringBuffer out = StringBuffer();
  int end = start;
  int i = start;
  String separator = '';
  while (true) {
    String sign = '';
    final Match? signMatch = _valueSignPattern.matchAsPrefix(source, i);
    int valueStart = i;
    if (signMatch != null) {
      sign = signMatch.group(0)!;
      valueStart = _skipSpaces(source, signMatch.end);
      if (sign == '-' || sign == '+') {
        valueStart = signMatch.end;
      } else {
        sign = r'\pm ';
      }
    }
    final Match? value = _valuePattern.matchAsPrefix(source, valueStart);
    if (value == null) {
      break;
    }
    out.write('$separator$sign${_value(value)}');
    end = value.end;
    final Match? next = _valueSeparatorPattern.matchAsPrefix(source, end);
    if (next == null) {
      break;
    }
    separator = next.group(1) == null ? '-' : r' {}\pm{} ';
    i = next.end;
  }
  return (tex: out.toString(), end: end);
}

String _value(Match match) {
  String? exponent(int group) => match.group(group) ?? match.group(group + 1);
  final String? number = match.group(1);
  if (number == null) {
    return '10^{${exponent(10)}}';
  }
  final String mantissa = _groupedDigits(number);
  if (exponent(3) case final String power) {
    final String times = match.group(2) == 'e' ? r'\cdot' : r'\times';
    return '$mantissa$times 10^{$power}';
  }
  if (exponent(6) case final String power) {
    final String mark = match.group(5)!;
    final String times = mark == '*' || mark == r'\cdot' ? r'\cdot' : r'\times';
    return '$mantissa$times 10^{$power}';
  }
  if (exponent(8) case final String power) {
    return '$mantissa^{$power}';
  }
  return mantissa;
}

final RegExp _numberPartsPattern = RegExp(r'^(\d*)(?:([.,])(\d+))?(.*)$');

/// Sets more than four digits on one side of the decimal mark in groups of
/// three, counted from the mark.
String _groupedDigits(String number) {
  final RegExpMatch parts = _numberPartsPattern.firstMatch(number)!;
  final String? mark = parts.group(2);
  final StringBuffer out = StringBuffer(
    _threes(parts.group(1)!, isFraction: false),
  );
  if (mark != null) {
    out
      ..write(mark == ',' ? '{,}' : '.')
      ..write(_threes(parts.group(3)!, isFraction: true));
  }
  out.write(parts.group(4));
  return out.toString();
}

String _threes(String digits, {required bool isFraction}) {
  if (digits.length <= 4) {
    return digits;
  }
  final List<String> groups = <String>[];
  int start = 0;
  int end = isFraction || digits.length % 3 == 0 ? 3 : digits.length % 3;
  while (start < digits.length) {
    groups.add(digits.substring(start, end.clamp(0, digits.length)));
    start = end;
    end += 3;
  }
  return groups.join(r'\mkern2mu ');
}

/// Translates unit symbols joined by spaces, dots and slashes. Digits after a
/// symbol are its power.
final class _UnitTranslator {
  _UnitTranslator(this._source, this._nesting) : _brackets = _Brackets(_source);

  final String _source;
  final _Brackets _brackets;
  final _Nesting _nesting;
  int _pos = 0;

  String translate() => _translateProduct().tex;

  /// Translates up to the end of the source, with everything after a slash as
  /// its denominator.
  ({String tex, bool isSingle}) _translateProduct() {
    final StringBuffer out = StringBuffer();
    int units = 0;
    if (_source.startsWith('/', _pos)) {
      // Nothing stands above a slash at the start.
      while (_source.startsWith('/', _pos)) {
        _pos++;
        out.write('/');
      }
      _pos = _skipSpaces(_source, _pos);
      units++;
    }
    while (_pos < _source.length) {
      final Match? separator = _unitBreakPattern.matchAsPrefix(_source, _pos);
      if (separator == null) {
        out.write(_readUnit());
        units++;
        continue;
      }
      _pos = separator.end;
      final String? mark = separator.group(1);
      if (mark == null) {
        out.write(r'\mkern3mu ');
      } else if (!mark.startsWith('/')) {
        out.write(r'\mkern1mu{\cdot}\mkern1mu ');
      } else {
        if (_pos >= _source.length) {
          break;
        }
        final bool isFraction = mark == '//';
        final ({String tex, bool isSingle}) denominator = _nesting.enter(
          _translateProduct,
        );
        if (isFraction) {
          return (
            tex: _textFraction(out.toString(), denominator.tex),
            isSingle: true,
          );
        }
        final bool isTight = units == 1 && denominator.isSingle;
        return (
          tex: '$out${isTight ? '/' : r'\,/\,'}${denominator.tex}',
          isSingle: false,
        );
      }
    }
    return (tex: out.toString(), isSingle: units == 1);
  }

  /// Reads one unit symbol with its powers.
  String _readUnit() {
    final StringBuffer out = StringBuffer();
    bool hasSymbol = false;
    while (_pos < _source.length &&
        _unitBreakPattern.matchAsPrefix(_source, _pos) == null) {
      final Match? degree = _degreePattern.matchAsPrefix(_source, _pos);
      if (degree != null) {
        out.write(r'{}^{\circ}');
        _pos = degree.end;
        continue;
      }
      final Match? number = hasSymbol
          ? null
          : _plainNumberPattern.matchAsPrefix(_source, _pos);
      if (number != null) {
        out.write(number.group(0));
        _pos = number.end;
        continue;
      }
      final Match? power = _unitPowerPattern.matchAsPrefix(_source, _pos);
      if (power != null) {
        out.write('^{${power.group(1)}}');
        _pos = power.end;
        continue;
      }
      switch (_source[_pos]) {
        case '^' || '_' when _source.startsWith('{', _pos + 1):
          final int close = _findMatchingBrace(_source, _pos + 1);
          final int end = close < _source.length ? close + 1 : close;
          out.write(_source.substring(_pos, end));
          _pos = end;
        case '{':
          final int close = _findMatchingBrace(_source, _pos);
          final String group = _source.substring(_pos + 1, close).trim();
          _pos = close < _source.length ? close + 1 : close;
          if (group.isNotEmpty) {
            out.write(
              '{${_nesting.enter(_UnitTranslator(group, _nesting).translate)}}',
            );
            hasSymbol = true;
          }
        case r'$':
          final int close = _closingDollar(_source, _pos, _nesting.span);
          out.write('\\text{\$${_source.substring(_pos + 1, close)}\$}');
          _pos = close + 1;
          hasSymbol = true;
        case r'\':
          final int nameEnd = _commandEnd(_source, _pos);
          final int end = _argumentsEnd(_brackets, nameEnd);
          final String command = _source.substring(_pos, end);
          _pos = end;
          if (end == nameEnd && _isAsciiAlpha(command.codeUnits.last)) {
            // The space ends the command name, so the unit goes on after it.
            _pos = _skipSpaces(_source, _pos);
            out.write('$command ');
            hasSymbol = _source[_pos - 1] != ' ';
          } else {
            out.write(command);
            hasSymbol = true;
          }
        case '%':
          _pos++;
          out.write(r'\%');
        default:
          out.write(_source[_pos]);
          _pos++;
          hasSymbol = true;
      }
    }
    return '\\mathrm{$out}';
  }
}

// ---------------------------------------------------------------------------
// Scanning
// ---------------------------------------------------------------------------

/// The dollar that ends the mathematics starting at [open].
int _closingDollar(String input, int open, SourceSpan? span) {
  final int close = _findClosingDollar(input, open + 1);
  if (close >= input.length) {
    throw TexMathSyntaxError(
      'Math mode is not properly terminated.',
      span: span,
    );
  }
  return close;
}

int _skipSpaces(String input, int index) {
  int i = index;
  while (i < input.length && _isSpace(input.codeUnitAt(i))) {
    i++;
  }
  return i;
}

/// The end of the arguments in braces and brackets directly after a command
/// name that ends at [nameEnd].
int _argumentsEnd(_Brackets brackets, int nameEnd) {
  final String input = brackets.source;
  int end = nameEnd;
  if (input.startsWith('[', end)) {
    final int close = brackets.closeOf(end);
    if (close >= input.length || !input.startsWith('{', close + 1)) {
      return end;
    }
    end = close + 1;
  }
  while (input.startsWith('{', end)) {
    final int close = _findMatchingBrace(input, end);
    if (close >= input.length) {
      return input.length;
    }
    end = close + 1;
  }
  return end;
}

int _findMatchingBrace(String input, int openIndex) {
  int depth = 0;
  for (int i = openIndex; i < input.length; i++) {
    final int cu = input.codeUnitAt(i);
    if (cu == 0x5C) {
      i++;
      continue;
    }
    if (cu == 0x7B) {
      depth++;
    } else if (cu == 0x7D) {
      depth--;
      if (depth == 0) {
        return i;
      }
    }
  }
  return input.length;
}

/// Finds the end of the bracket arguments of [source].
///
/// All of them are found in one pass, since text with many opening brackets and
/// no closing one would otherwise be scanned to its end for each.
final class _Brackets {
  _Brackets(this.source);

  final String source;

  /// For each position outside an escape, the first `]` from there on that is
  /// not inside braces, or the length of [source].
  late final List<int> _closes = _findCloses();

  /// The `]` that closes the bracket at [open], or the length of [source].
  int closeOf(int open) => _closes[open + 1];

  List<int> _findCloses() {
    final int length = source.length;
    final List<int> braceEnds = List<int>.filled(length, length);
    final List<int> openBraces = <int>[];
    for (int i = 0; i < length; i++) {
      switch (source.codeUnitAt(i)) {
        case 0x5C:
          i++;
        case 0x7B:
          openBraces.add(i);
        case 0x7D when openBraces.isNotEmpty:
          braceEnds[openBraces.removeLast()] = i;
      }
    }
    final List<int> closes = List<int>.filled(length + 2, length);
    for (int i = length - 1; i >= 0; i--) {
      closes[i] = switch (source.codeUnitAt(i)) {
        0x5D => i,
        0x5C => closes[i + 2],
        0x7B => closes[braceEnds[i] + 1],
        _ => closes[i + 1],
      };
    }
    return closes;
  }
}

int _findClosingDollar(String input, int start) {
  for (int i = start; i < input.length; i++) {
    final int cu = input.codeUnitAt(i);
    if (cu == 0x5C) {
      i++;
      continue;
    }
    if (cu == 0x24) {
      return i;
    }
  }
  return input.length;
}

int _commandEnd(String input, int backslashIndex) {
  if (backslashIndex + 1 >= input.length) {
    return input.length;
  }
  int i = backslashIndex + 1;
  if (_isAsciiAlpha(input.codeUnitAt(i))) {
    while (i < input.length && _isAsciiAlpha(input.codeUnitAt(i))) {
      i++;
    }
    return i;
  }
  return i + 1;
}

bool _isSpace(int cu) => cu == 0x20 || cu == 0x09 || cu == 0x0A || cu == 0x0D;

bool _isAsciiAlpha(int cu) =>
    (cu >= 0x41 && cu <= 0x5A) || (cu >= 0x61 && cu <= 0x7A);
