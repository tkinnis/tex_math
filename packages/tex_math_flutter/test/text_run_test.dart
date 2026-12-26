import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tex_math/tex_math.dart' show RuleItem;
import 'package:tex_math_flutter/src/isolate_layouter_web.dart' as web_layouter;
import 'package:tex_math_flutter/src/selection_adapter.dart' show RenderTexMath;
import 'package:tex_math_flutter/tex_math_flutter.dart';

/// Thai, which the math font has no glyphs for. The test font draws each of the
/// characters one em wide, and layout without measuring reserves 0.6 em.
const String _thai = 'กขค';
const TexMathTextRun _run = TexMathTextRun(_thai);
const String _source = '\\text{$_thai}\\rule{1em}{1em}';

void main() {
  late MathFont font;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    font = await TexMathFontBundle.loadMathFont();
  });

  Widget host(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  RenderTexMath renderBox(WidgetTester tester) =>
      tester.allRenderObjects.whereType<RenderTexMath>().single;

  void expectMeasured(DisplayList list) {
    final TextItem text = list.items.whereType<TextItem>().single;
    expect(text.run, _run);
    expect(text.widthEm, closeTo(3.0, 1e-6));
    expect(
      list.items.whereType<RuleItem>().single.xEm,
      closeTo(3.0, 1e-6),
      reason: 'what follows the text starts where the text ends',
    );
  }

  /// The horizontal extent of the painted pixels in [color], in ems.
  Future<(double, double)> paintedExtent(
    WidgetTester tester,
    DisplayList list,
    Color color,
  ) async {
    const double fontSize = 40;
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    TexMathDisplayPainter.paintDisplayList(
      Canvas(recorder),
      displayList: list,
      theme: const TexMathThemeData(
        foreground: Colors.black,
        accent: Colors.black,
        error: Colors.black,
        muted: Colors.black,
      ),
      fontSize: fontSize,
      font: font,
      pathCache: TexMathPathCache(),
    );
    const int width = 400;
    const int height = 80;
    final ByteData bytes = (await tester.runAsync(() async {
      final ui.Image image = await recorder.endRecording().toImage(
        width,
        height,
      );
      return (await image.toByteData())!;
    }))!;
    int left = width;
    int right = -1;
    for (int y = 0; y < height; y++) {
      for (int x = 0; x < width; x++) {
        final int i = (y * width + x) * 4;
        final bool isColor =
            bytes.getUint8(i + 3) == 255 &&
            bytes.getUint8(i) == (color.r * 255).round() &&
            bytes.getUint8(i + 1) == (color.g * 255).round() &&
            bytes.getUint8(i + 2) == (color.b * 255).round();
        if (isColor) {
          left = x < left ? x : left;
          right = x > right ? x : right;
        }
      }
    }
    return (left / fontSize, (right + 1) / fontSize);
  }

  /// Tells the framework that the platform's fonts are others now.
  Future<void> changeFonts(WidgetTester tester) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        SystemChannels.system.name,
        SystemChannels.system.codec.encodeMessage(<String, Object?>{
          'type': 'fontsChange',
        }),
        (_) {},
      );

  test('a run is measured in the font that draws it', () {
    expect(measureTexMathTextRun(_run), closeTo(3.0, 1e-6));
    expect(
      TexMathEngine(
        font: font,
      ).render(_source).displayList.items.whereType<TextItem>().single.widthEm,
      closeTo(1.8, 1e-9),
    );
  });

  testWidgets('the widget lays text out with its measured width', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(host(TexMath(_source, font: font)));
    expectMeasured(renderBox(tester).displayList);
  });

  testWidgets('a background layouter returns the measured width', (
    WidgetTester tester,
  ) async {
    final TexMathIsolateLayouter layouter = (await tester.runAsync(
      TexMathIsolateLayouter.withBundledFont,
    ))!;
    addTearDown(layouter.dispose);
    final RenderResult result = (await tester.runAsync(
      () => layouter.renderInBackground(_source),
    ))!;
    expectMeasured(result.displayList);
    expect(layouter.getCached(_source), same(result));
    layouter.evictMeasuredText();
    expect(layouter.getCached(_source), isNull);

    // Text that draws nothing still takes its measured room.
    final RenderResult hidden = (await tester.runAsync(
      () => layouter.renderInBackground('\\phantom{\\text{$_thai}}'),
    ))!;
    expect(hidden.displayList.metrics.widthEm, closeTo(3.0, 1e-6));
    await tester.runAsync(layouter.dispose);
  });

  testWidgets('the web layouter returns the measured width', (
    WidgetTester tester,
  ) async {
    final web_layouter.TexMathIsolateLayouter layouter =
        web_layouter.TexMathIsolateLayouter();
    final RenderResult result = (await tester.runAsync(
      () => layouter.renderInBackground(_source, font: font),
    ))!;
    expectMeasured(result.displayList);
    await layouter.dispose();
  });

  testWidgets('the painter draws a run within its reserved width', (
    WidgetTester tester,
  ) async {
    const Color red = Color(0xFFFF0000);
    DisplayList listOf(double widthEm) => DisplayList(
      metrics: const DisplayMetrics(widthEm: 8, heightEm: 1, depthEm: 0.4),
      items: <DisplayItem>[
        TextItem(
          run: _run,
          xEm: 1,
          yEm: 0,
          widthEm: widthEm,
          colorRole: TexMathColorRole.custom,
          customColor: 0xFFFF0000,
        ),
      ],
    );

    final (double left, double right) = await paintedExtent(
      tester,
      listOf(3),
      red,
    );
    // The glyphs of the test font keep a small margin inside their advance.
    expect(left, inInclusiveRange(1, 1.2));
    expect(right, inInclusiveRange(3.8, 4));
    final (double tightLeft, double tightRight) = await paintedExtent(
      tester,
      listOf(1.5),
      red,
    );
    expect(tightLeft - 1, closeTo((left - 1) / 2, 0.03));
    expect(tightRight - 1, closeTo((right - 1) / 2, 0.03));
  });

  testWidgets('a selection covers the whole run', (WidgetTester tester) async {
    await tester.pumpWidget(
      host(
        TexMath(_source, font: font, textStyle: const TextStyle(fontSize: 20)),
      ),
    );
    final RenderTexMath box = renderBox(tester);
    box.dispatchSelectionEvent(
      SelectWordSelectionEvent(
        globalPosition: box.localToGlobal(
          Offset(50, box.displayList.metrics.baselineEm * 20 - 4),
        ),
      ),
    );
    final Rect selected = box.value.selectionRects.single;
    expect(selected.left, closeTo(0, 0.01));
    expect(selected.right, closeTo(60, 0.01));
    expect(selected.height, closeTo(0.95 * 20, 0.01));
  });

  testWidgets('new platform fonts measure and draw the text again', (
    WidgetTester tester,
  ) async {
    final TexMathPathCache cache = TexMathPathCache();
    int layouts = 0;
    await tester.pumpWidget(
      host(
        TexMath(
          _source,
          font: font,
          pathCache: cache,
          debugOnLayout: () => layouts++,
        ),
      ),
    );
    expect(layouts, 1);
    expect(cache.textPainterBuildCount, 1);

    await changeFonts(tester);
    await tester.pump();
    expect(layouts, 2);
    expect(cache.textPainterDisposedCount, 1);
    expect(cache.textPainterBuildCount, 2);
    expectMeasured(renderBox(tester).displayList);
  });

  testWidgets('new platform fonts empty the measured results of a layouter', (
    WidgetTester tester,
  ) async {
    // The second formula holds no such text, but shares the layouter.
    for (final String shown in <String>[_source, 'x']) {
      final TexMathIsolateLayouter layouter = (await tester.runAsync(
        TexMathIsolateLayouter.withBundledFont,
      ))!;
      await tester.runAsync(() async {
        await layouter.renderInBackground(_source);
        await layouter.renderInBackground('x');
      });
      await tester.pumpWidget(
        host(TexMath(shown, key: ValueKey<String>(shown), layouter: layouter)),
      );
      expect(layouter.getCached(_source), isNotNull);

      await changeFonts(tester);
      expect(layouter.getCached(_source), isNull, reason: 'with $shown shown');
      expect(layouter.getCached('x'), isNotNull);
      await tester.pump();
      if (shown == _source) {
        expectMeasured(renderBox(tester).displayList);
      }
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(layouter.dispose);
    }
  });
}
