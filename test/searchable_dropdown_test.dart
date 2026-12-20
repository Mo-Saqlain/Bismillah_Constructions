import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bismillah_constructions/mobile/features/common/searchable_dropdown.dart';

void main() {
  const names = ['Cement Bilal', 'Ali Traders', 'Zubair', 'Bilal Steel'];
  String? picked;

  Future<void> pump(WidgetTester tester, {String? value}) async {
    picked = value;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Column(children: [
          const TextField(key: Key('other')),
          StatefulBuilder(
            builder: (_, setState) => SearchableDropdown<String>(
              items: names,
              value: picked,
              labelOf: (n) => n,
              searchOf: (n) => n == 'Zubair' ? '0300999' : '',
              labelText: 'Supplier',
              onChanged: (v) => setState(() => picked = v),
            ),
          ),
        ]),
      ),
    ));
    await tester.pumpAndSettle();
  }

  final field = find.byType(TextField).last;
  final arrow = find.byType(IconButton);
  TextEditingController ctrl(WidgetTester t) =>
      t.widget<TextField>(field).controller!;

  // Types as a keyboard does: into whatever holds the text connection,
  // replacing the selection. (enterText would focus the field itself.)
  Future<void> type(WidgetTester tester, String s) async {
    expect(tester.testTextInput.hasAnyClients, isTrue,
        reason: 'the text field must be receiving keystrokes');
    final v = ctrl(tester).value;
    tester.testTextInput.updateEditingValue(
        v.replaced(v.selection, s).copyWith(
            selection:
                TextSelection.collapsed(offset: v.selection.start + s.length)));
    await tester.pumpAndSettle();
  }

  Finder item(String n) => find.widgetWithText(MenuItemButton, n).hitTestable();

  for (final viaArrow in [true, false]) {
    final how = viaArrow ? 'the arrow' : 'the field';
    testWidgets('clicking $how lets you type straight away', (tester) async {
      await pump(tester);
      await tester.tap(viaArrow ? arrow : field);
      await tester.pumpAndSettle();
      expect(item('Zubair'), findsOneWidget);

      await type(tester, 'b');
      expect(item('Ali Traders'), findsNothing);
      // Starts-with first, whatever the list order.
      expect(tester.getTopLeft(item('Bilal Steel')).dy,
          lessThan(tester.getTopLeft(item('Cement Bilal')).dy));

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(picked, 'Bilal Steel');
      expect(ctrl(tester).text, 'Bilal Steel');
    });

    testWidgets('clicking $how over a picked value replaces it on typing',
        (tester) async {
      await pump(tester, value: 'Ali Traders');
      await tester.tap(viaArrow ? arrow : field);
      await tester.pumpAndSettle();
      expect(item('Zubair'), findsOneWidget, reason: 'full list on opening');

      await type(tester, 'z');
      expect(ctrl(tester).text, 'z');
      await tester.tap(item('Zubair'));
      await tester.pumpAndSettle();
      expect(picked, 'Zubair');
      expect(ctrl(tester).text, 'Zubair');

      // And again from the arrow: full list, not the last search.
      await tester.tap(arrow);
      await tester.pumpAndSettle();
      expect(item('Ali Traders'), findsOneWidget);
    });
  }

  testWidgets('leaving without picking restores the selection',
      (tester) async {
    await pump(tester, value: 'Ali Traders');
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    await type(tester, 'z');
    await tester.tap(find.byKey(const Key('other')));
    await tester.pumpAndSettle();
    expect(picked, 'Ali Traders');
    expect(ctrl(tester).text, 'Ali Traders');
  });

  testWidgets('a phone number match can be picked with Enter', (tester) async {
    await pump(tester);
    await tester.tap(arrow);
    await tester.pumpAndSettle();
    await type(tester, '0300');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(picked, 'Zubair');
  });
}
