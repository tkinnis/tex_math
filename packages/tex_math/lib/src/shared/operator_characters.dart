import '../ast.dart';

/// Classes of the operator characters outside ASCII, as inclusive ranges in
/// ascending order. They follow the operator dictionary of MathML, which gives
/// `≤` the space of a relation and `±` that of a binary operator.
const List<(int, int, TexMathAtomClass)> _operatorRanges =
    <(int, int, TexMathAtomClass)>[
      (0x00B1, 0x00B1, TexMathAtomClass.bin),
      (0x00B7, 0x00B7, TexMathAtomClass.bin),
      (0x00D7, 0x00D7, TexMathAtomClass.bin),
      (0x00F7, 0x00F7, TexMathAtomClass.bin),
      (0x2020, 0x2022, TexMathAtomClass.bin),
      (0x2026, 0x2026, TexMathAtomClass.inner),
      (0x2043, 0x2044, TexMathAtomClass.bin),
      (0x2190, 0x21FF, TexMathAtomClass.rel),
      (0x2208, 0x220D, TexMathAtomClass.rel),
      (0x220E, 0x220E, TexMathAtomClass.bin),
      (0x220F, 0x2211, TexMathAtomClass.op),
      (0x2212, 0x2219, TexMathAtomClass.bin),
      (0x221D, 0x221D, TexMathAtomClass.rel),
      (0x2223, 0x2226, TexMathAtomClass.rel),
      (0x2227, 0x222A, TexMathAtomClass.bin),
      (0x222B, 0x2233, TexMathAtomClass.op),
      (0x2234, 0x2235, TexMathAtomClass.rel),
      (0x2236, 0x2236, TexMathAtomClass.bin),
      (0x2237, 0x2237, TexMathAtomClass.rel),
      (0x2238, 0x2238, TexMathAtomClass.bin),
      (0x2239, 0x223E, TexMathAtomClass.rel),
      (0x223F, 0x2240, TexMathAtomClass.bin),
      (0x2241, 0x228B, TexMathAtomClass.rel),
      (0x228C, 0x228E, TexMathAtomClass.bin),
      (0x228F, 0x2292, TexMathAtomClass.rel),
      (0x2293, 0x229B, TexMathAtomClass.bin),
      (0x229C, 0x229C, TexMathAtomClass.rel),
      (0x229D, 0x22A1, TexMathAtomClass.bin),
      (0x22A2, 0x22A3, TexMathAtomClass.rel),
      (0x22A6, 0x22B8, TexMathAtomClass.rel),
      (0x22B9, 0x22BD, TexMathAtomClass.bin),
      (0x22C0, 0x22C3, TexMathAtomClass.op),
      (0x22C4, 0x22C7, TexMathAtomClass.bin),
      (0x22C8, 0x22C8, TexMathAtomClass.rel),
      (0x22C9, 0x22CC, TexMathAtomClass.bin),
      (0x22CD, 0x22CD, TexMathAtomClass.rel),
      (0x22CE, 0x22CF, TexMathAtomClass.bin),
      (0x22D0, 0x22D1, TexMathAtomClass.rel),
      (0x22D2, 0x22D3, TexMathAtomClass.bin),
      (0x22D4, 0x22ED, TexMathAtomClass.rel),
      (0x22EF, 0x22F1, TexMathAtomClass.inner),
      (0x22F2, 0x22FF, TexMathAtomClass.rel),
      (0x2305, 0x2306, TexMathAtomClass.bin),
      (0x2322, 0x2323, TexMathAtomClass.rel),
      (0x25B3, 0x25B3, TexMathAtomClass.bin),
      (0x25B5, 0x25B5, TexMathAtomClass.bin),
      (0x25B9, 0x25B9, TexMathAtomClass.bin),
      (0x25BD, 0x25BD, TexMathAtomClass.bin),
      (0x25BF, 0x25BF, TexMathAtomClass.bin),
      (0x25C3, 0x25C3, TexMathAtomClass.bin),
      (0x25EF, 0x25EF, TexMathAtomClass.bin),
      (0x2794, 0x2794, TexMathAtomClass.rel),
      (0x2795, 0x2797, TexMathAtomClass.bin),
      (0x2798, 0x27A1, TexMathAtomClass.rel),
      (0x27A5, 0x27AF, TexMathAtomClass.rel),
      (0x27B1, 0x27BE, TexMathAtomClass.rel),
      (0x27C2, 0x27C2, TexMathAtomClass.rel),
      (0x27CB, 0x27CB, TexMathAtomClass.bin),
      (0x27CD, 0x27CD, TexMathAtomClass.bin),
      (0x27F0, 0x27FF, TexMathAtomClass.rel),
      (0x2900, 0x297F, TexMathAtomClass.rel),
      (0x2981, 0x2982, TexMathAtomClass.rel),
      (0x29B6, 0x29B7, TexMathAtomClass.rel),
      (0x29B8, 0x29B8, TexMathAtomClass.bin),
      (0x29B9, 0x29B9, TexMathAtomClass.rel),
      (0x29BC, 0x29BC, TexMathAtomClass.bin),
      (0x29C0, 0x29C1, TexMathAtomClass.rel),
      (0x29C4, 0x29C8, TexMathAtomClass.bin),
      (0x29CE, 0x29D3, TexMathAtomClass.rel),
      (0x29D4, 0x29D7, TexMathAtomClass.bin),
      (0x29DF, 0x29DF, TexMathAtomClass.rel),
      (0x29E1, 0x29E1, TexMathAtomClass.rel),
      (0x29E2, 0x29E2, TexMathAtomClass.bin),
      (0x29E3, 0x29E6, TexMathAtomClass.rel),
      (0x29F4, 0x29F4, TexMathAtomClass.rel),
      (0x29F5, 0x29FB, TexMathAtomClass.bin),
      (0x2A00, 0x2A1C, TexMathAtomClass.op),
      (0x2A1D, 0x2A65, TexMathAtomClass.bin),
      (0x2A66, 0x2ADA, TexMathAtomClass.rel),
      (0x2ADB, 0x2ADD, TexMathAtomClass.bin),
      (0x2ADE, 0x2AEB, TexMathAtomClass.rel),
      (0x2AEE, 0x2AEE, TexMathAtomClass.rel),
      (0x2AEF, 0x2AF1, TexMathAtomClass.bin),
      (0x2AF2, 0x2AF5, TexMathAtomClass.rel),
      (0x2AF6, 0x2AF6, TexMathAtomClass.bin),
      (0x2AF7, 0x2AFA, TexMathAtomClass.rel),
      (0x2AFB, 0x2AFB, TexMathAtomClass.bin),
      (0x2AFC, 0x2AFC, TexMathAtomClass.op),
      (0x2AFD, 0x2AFE, TexMathAtomClass.bin),
      (0x2AFF, 0x2AFF, TexMathAtomClass.op),
      (0x2B00, 0x2B11, TexMathAtomClass.rel),
      (0x2B30, 0x2B4F, TexMathAtomClass.rel),
      (0x2B5A, 0x2B73, TexMathAtomClass.rel),
      (0x2B76, 0x2B7D, TexMathAtomClass.rel),
      (0x2B80, 0x2B8F, TexMathAtomClass.rel),
      (0x2B94, 0x2B95, TexMathAtomClass.rel),
      (0x2BA0, 0x2BB8, TexMathAtomClass.rel),
    ];

/// Returns the class of the operator character [codePoint], or null for a
/// character that stands for something else.
TexMathAtomClass? operatorCharacterClass(int codePoint) {
  int low = 0;
  int high = _operatorRanges.length - 1;
  while (low <= high) {
    final int middle = (low + high) >> 1;
    final (int first, int last, TexMathAtomClass atomClass) =
        _operatorRanges[middle];
    if (codePoint < first) {
      high = middle - 1;
    } else if (codePoint > last) {
      low = middle + 1;
    } else {
      return atomClass;
    }
  }
  return null;
}
