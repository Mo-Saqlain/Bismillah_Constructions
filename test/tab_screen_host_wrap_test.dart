import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

const _labels = [
  'History',
  'Material Buy (Credit)',
  'Material Buy (Counter)',
  'Labour Payment',
  'Labour on Credit',
  'Supplier Payment',
  'Wallet Transfer',
];

Future<void> _pump(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TabScreenHost(
          screens: [
            for (final l in _labels)
              SubScreen(Icons.circle, l, (_) => Text('body $l')),
          ],
        ),
      ),
    ),
  );
}

/// The tappable cell (InkWell) that holds each label, in label order.
List<Rect> _cells(WidgetTester tester) => [
      for (final l in _labels)
        tester.getRect(find
            .ancestor(of: find.text(l), matching: find.byType(InkWell))
            .first),
    ];

void main() {
  // The test font is far wider than a real one, so derive window widths
  // from the measured cell width instead of hard-coding pixels.
  Future<double> naturalCellWidth(WidgetTester tester) async {
    await _pump(tester, 6000);
    final cells = _cells(tester);
    expect(cells.map((r) => r.top).toSet().length, 1,
        reason: 'a very wide window keeps every tab on one row');
    return cells.first.width;
  }

  testWidgets('wide window: one row of equal-width tabs', (tester) async {
    final w = await naturalCellWidth(tester);
    expect(tester.takeException(), isNull);

    final cells = _cells(tester);
    expect(cells.map((r) => r.width).toSet().length, 1);
    // Natural width, not stretched across the whole window.
    expect(cells.first.width, w);
    expect(cells.last.right, lessThan(6000 - 100));
  });

  testWidgets('narrow window: sub-tabs form an aligned grid, not a scroller',
      (tester) async {
    final natural = await naturalCellWidth(tester);
    // Room for exactly 3 columns, with a little slack that must be spread
    // across the cells rather than left as a ragged right edge.
    final width = natural * 3 + 12 + 40;
    await _pump(tester, width);

    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(tester.takeException(), isNull);

    final cells = _cells(tester);

    // Uniform cells.
    expect(cells.map((r) => r.width).toSet().length, 1);
    expect(cells.map((r) => r.height).toSet().length, 1);

    // 7 tabs / 3 columns = 3 rows.
    final tops = cells.map((r) => r.top).toSet().toList()..sort();
    expect(tops.length, 3);

    // Columns line up: the nth cell of every row shares the same left edge,
    // and every row starts at the same top as its first cell.
    const cols = 3;
    for (var i = 0; i < cells.length; i++) {
      expect(cells[i].left, cells[i % cols].left,
          reason: 'cell $i should align with column ${i % cols}');
      expect(cells[i].top, tops[i ~/ cols]);
    }

    // Wrapped rows stretch to the full strip width (6px padding each side):
    // no ragged right edge. Allow the few px lost to floor() rounding.
    expect(cells[cols - 1].right, closeTo(width - 6, cols.toDouble()));

    // Nothing is clipped past the window.
    for (final r in cells) {
      expect(r.right, lessThanOrEqualTo(width));
    }

    // A tab on the last row is still tappable.
    await tester.tap(find.text('Wallet Transfer'));
    await tester.pump();
    expect(find.text('body Wallet Transfer'), findsOneWidget);
  });

  testWidgets('very narrow window: one column, no overflow', (tester) async {
    await _pump(tester, 220);
    expect(tester.takeException(), isNull);

    final cells = _cells(tester);
    expect(cells.map((r) => r.left).toSet().length, 1);
    expect(cells.map((r) => r.top).toSet().length, _labels.length);
  });
}
