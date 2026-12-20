import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bismillah_constructions/desktop/screens/expense_sheet_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';
import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/db/local_db.dart';
import 'package:bismillah_constructions/shared/data/repositories/entity_repository.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';
import 'package:bismillah_constructions/shared/data/services/expense_sheet_service.dart';
import 'package:bismillah_constructions/shared/data/sync/sync_service.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database db;
  late LedgerRepository ledger;
  late EntityRepository entities;
  late String supplierId;
  late String projectId;

  Future<void> setUpDb(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.runAsync(() async {
      db = await openDatabase(
        inMemoryDatabasePath,
        version: 24,
        onCreate: (d, v) async => LocalDb.instance.applySchemaForTests(d),
      );
      ledger = LedgerRepository(db);
      entities = EntityRepository(db);
      projectId = (await entities.createProject(name: 'Atif House')).id;
      supplierId = (await entities.createSupplier(name: 'Ali Traders')).id;
    });
    addTearDown(() => tester.runAsync(db.close));
  }

  // sqflite_ffi answers on a real isolate: let real time pass, then flush
  // the fake-async microtasks those answers scheduled.
  Future<void> settle(WidgetTester tester, [int rounds = 15]) async {
    for (var i = 0; i < rounds; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  Future<void> pump(WidgetTester tester, Widget home) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dbProvider.overrideWith((ref) async => db),
        syncServiceFutureProvider
            .overrideWith((ref) async => SyncService(ledger, entities)),
      ],
      child: MaterialApp(home: home),
    ));
    await settle(tester);
  }

  // The record bar's number box (its hint reads "New").
  final box = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'New');
  String numberBox(WidgetTester tester) =>
      tester.widget<TextField>(box).controller!.text;

  testWidgets('form record bar steps back through saved records and edits one',
      (tester) async {
    await setUpDb(tester);
    late String first;
    await tester.runAsync(() async {
      first = await ledger.postSupplierPay(
          amount: 5000, supplierId: supplierId, paidFrom: Accounts.cash);
      await ledger.postSupplierPay(
          amount: 7000, supplierId: supplierId, paidFrom: Accounts.cash);
      // A different form's record sits between, and is skipped.
      await ledger.postPersonalDraw(amount: 50, paidFrom: Accounts.cash);
    });
    await pump(
        tester,
        TransactionFormScreen(
            kind: TxnKind.supplierPay, onSaved: () {}));

    expect(numberBox(tester), '');
    expect(find.text('New Supplier Payment · 2 saved'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous record'));
    await settle(tester);
    expect(numberBox(tester), '2');
    expect(find.text('7000'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous record'));
    await settle(tester);
    expect(numberBox(tester), '1');
    expect(find.text('5000'), findsOneWidget);

    // A saved record opens read-only; Edit unlocks it.
    expect(find.text('Saved record, read only. Tap Edit to change it.'),
        findsOneWidget);
    expect(find.text('Update Transaction'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Edit'));
    await tester.pump();

    await tester.enterText(find.text('5000'), '5500');
    await tester.pump();
    await tester.tap(find.text('Update Transaction'));
    await tester.pumpAndSettle();
    // Saving asks first; No leaves the ledger alone.
    expect(find.text('Do you want to change transaction No. 1? The ledgers '
        'and balances will be updated.'), findsOneWidget);
    await tester.tap(find.text('No'));
    await settle(tester);
    await tester.runAsync(() async {
      expect((await ledger.entriesForTransaction(first)).first.debit, 5000);
    });

    await tester.tap(find.text('Update Transaction'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, change it'));
    await settle(tester, 30);

    expect(find.textContaining('No. 1 updated'), findsOneWidget);
    expect(numberBox(tester), '1', reason: 'stays on the record, like Access');
    await tester.runAsync(() async {
      final legs = await ledger.entriesForTransaction(first);
      expect(legs.first.debit, 5500);
      expect(legs.first.voucherNo, 1);
    });

    // Typing another form's number offers to open it there.
    await tester.enterText(box, '3');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    await settle(tester);
    expect(find.textContaining('No. 3 is a '), findsOneWidget);
  });

  testWidgets('sheet record bar reopens a saved sheet and saves an edit',
      (tester) async {
    await setUpDb(tester);
    await tester.runAsync(() async {
      await entities.addMaterialType('Cement', uom: 'bag');
      await ExpenseSheetService(ledger, entities).postMaterialSheet(
        projectId: projectId,
        date: DateTime(2026, 12, 10, 9),
        lines: [
          MaterialSheetLine(
              materialType: 'Cement',
              uom: 'bag',
              amount: 1000,
              quantity: 2,
              supplierId: supplierId),
          const MaterialSheetLine(
              materialType: 'Cement',
              uom: 'bag',
              amount: 300,
              counter: true,
              paidFrom: Accounts.cash),
        ],
      );
    });
    await pump(tester, const ExpenseSheetScreen());
    expect(find.text('New'), findsWidgets);

    await tester.tap(find.byTooltip('Previous record'));
    await settle(tester, 25);
    expect(find.text('1 of 1'), findsOneWidget);
    expect(find.byType(Checkbox), findsNWidgets(2));
    expect(find.text('Save changes'), findsNothing,
        reason: 'a saved sheet opens read-only');
    await tester.tap(find.widgetWithText(FilledButton, 'Edit'));
    await tester.pump();
    expect(find.text('Save changes'), findsOneWidget);

    await tester.enterText(find.text('1000'), '1200');
    await tester.pump();
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Yes, change it'));
    await settle(tester, 30);
    expect(find.textContaining('No. 1 updated'), findsOneWidget);

    await tester.runAsync(() async {
      expect(await ledger.supplierPayableBalance(supplierId), 1200);
      expect(await ledger.accountBalance(Accounts.cash.id), -300);
      final index = await ledger.voucherIndex();
      expect(index.map((t) => t.voucherNo).toSet(), {1});
    });
  });

  testWidgets('Edit stays on screen when the window is narrow',
      (tester) async {
    await setUpDb(tester);
    tester.view.physicalSize = const Size(752, 520);
    await tester.runAsync(() async {
      await entities.addMaterialType('Cement', uom: 'bag');
      await ExpenseSheetService(ledger, entities).postMaterialSheet(
        projectId: projectId,
        date: DateTime(2026, 12, 10, 9),
        lines: [
          MaterialSheetLine(
              materialType: 'Cement', amount: 1000, supplierId: supplierId),
        ],
      );
    });
    await pump(tester, const ExpenseSheetScreen());
    await tester.tap(find.byTooltip('Previous record'));
    await settle(tester, 25);

    final edits = find.text('Edit');
    expect(edits, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      final r = tester.getRect(edits.at(i));
      expect(r.right, lessThan(752));
      expect(r.bottom, lessThan(520));
    }
    await tester.tap(find.widgetWithText(FilledButton, 'Edit'));
    await tester.pump();
    expect(find.text('Save changes').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
