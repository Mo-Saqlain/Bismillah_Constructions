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

/// Columns in the first row of the grid.
int _firstRowCols(List<Rect> cells) =>
    cells.where((r) => r.top == cells.first.top).length;

void main() {
  testWidgets('wide window: never more than four sub-tabs per row',
      (tester) async {
    const width = 6000.0;
    await _pump(tester, width);
    expect(tester.takeException(), isNull);

    final cells = _cells(tester);
    expect(cells.map((r) => r.width).toSet().length, 1);
    // 7 tabs at 4 per row = 2 rows, columns aligned.
    final tops = cells.map((r) => r.top).toSet().toList()..sort();
    expect(tops.length, 2);
    expect(_firstRowCols(cells), 4);
    for (var i = 0; i < cells.length; i++) {
      expect(cells[i].left, cells[i % 4].left);
    }
    // Quarter-width cells fill the strip (6px padding each side).
    expect(cells[3].right, closeTo(width - 6, 4));
  });

  testWidgets('few sub-tabs keep the same quarter-width cells', (tester) async {
    const width = 6000.0;
    tester.view.physicalSize = const Size(width, 600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TabScreenHost(screens: [
          SubScreen(Icons.circle, 'A', (_) => const Text('a')),
          SubScreen(Icons.circle, 'B', (_) => const Text('b')),
        ]),
      ),
    ));
    final a = tester.getRect(
        find.ancestor(of: find.text('A'), matching: find.byType(InkWell)).first);
    expect(a.width, closeTo((width - 12) / 4, 1));
  });

  testWidgets('narrow window: sub-tabs form an aligned grid, not a scroller',
      (tester) async {
    // The test font is far wider than a real one, so find a window width
    // that fits exactly 3 columns instead of hard-coding pixels.
    var width = 3000.0;
    while (true) {
      await _pump(tester, width);
      if (_firstRowCols(_cells(tester)) == 3) break;
      width -= 10;
    }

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
