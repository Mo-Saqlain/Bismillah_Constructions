import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bismillah_constructions/desktop/screens/expense_sheet_screen.dart';
import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/core/txn_memo.dart';
import 'package:bismillah_constructions/shared/data/db/local_db.dart';
import 'package:bismillah_constructions/shared/data/models/labour_type_def.dart';
import 'package:bismillah_constructions/shared/data/models/material_type_def.dart';
import 'package:bismillah_constructions/shared/data/models/party.dart';
import 'package:bismillah_constructions/shared/data/models/project.dart';
import 'package:bismillah_constructions/shared/data/repositories/entity_repository.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';
import 'package:bismillah_constructions/shared/data/services/expense_sheet_service.dart';
import 'package:bismillah_constructions/shared/data/sync/sync_service.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  group('memo helpers', () {
    test('material memo keeps the single-form format', () {
      expect(
        buildMaterialMemo(
            materialType: 'Cement',
            uom: 'bag',
            amount: 120000,
            quantity: 100,
            description: 'slab'),
        'Cement · 100 bag · @ Rs 1200/bag · slab',
      );
      expect(
        buildMaterialMemo(materialType: 'Sand', uom: '', amount: 5000),
        'Sand',
      );
      expect(
        buildMaterialMemo(
            materialType: 'Steel', uom: '', amount: 1000, quantity: 3),
        'Steel · 3 · @ Rs 333.33',
      );
    });

    test('labour memo', () {
      expect(
          buildLabourMemo(labourType: 'Mason', workers: 4, description: 'roof'),
          'Mason · 4 workers · roof');
      expect(buildLabourMemo(workers: 1), '1 worker');
      expect(buildLabourMemo(), isNull);
    });
  });

  group('lineTimes', () {
    test('keeps row order, 1 ms apart', () {
      final base = DateTime(2026, 12, 10, 14, 0);
      final t = ExpenseSheetService.lineTimes(base, 3);
      expect(t, [
        base,
        base.add(const Duration(milliseconds: 1)),
        base.add(const Duration(milliseconds: 2)),
      ]);
    });

    test('never spills past midnight into the next day', () {
      final base = DateTime(2026, 12, 10, 23, 59, 59, 999);
      final t = ExpenseSheetService.lineTimes(base, 5);
      expect(t.every((d) => d.day == 10), isTrue);
      for (var i = 1; i < t.length; i++) {
        expect(t[i].isAfter(t[i - 1]), isTrue);
      }
    });
  });

  group('posting', () {
    late Database db;
    late EntityRepository entities;
    late LedgerRepository ledger;
    late ExpenseSheetService svc;
    late String projectId;

    setUp(() async {
      db = await openDatabase(
        inMemoryDatabasePath,
        version: 23,
        onCreate: (d, v) async => LocalDb.instance.applySchemaForTests(d),
      );
      entities = EntityRepository(db);
      ledger = LedgerRepository(db);
      svc = ExpenseSheetService(ledger, entities);
      projectId = (await entities.createProject(
              name: 'Gulberg House',
              budget: 5000000))
          .id;
    });

    tearDown(() => db.close());

    test('material sheet: credit rows owe the supplier, counter rows hit cash',
        () async {
      final ali = await entities.createSupplier(
          name: 'Ali Traders', category: SupplierCategory.material);
      final date = DateTime(2026, 12, 9, 11);

      final res = await svc.postMaterialSheet(
        projectId: projectId,
        date: date,
        lines: [
          MaterialSheetLine(
              materialType: 'Cement',
              uom: 'bag',
              amount: 120000,
              quantity: 100,
              supplierId: ali.id,
              memo: 'slab'),
          const MaterialSheetLine(
              materialType: 'Nails',
              amount: 2500,
              counter: true,
              paidFrom: Accounts.cash),
          // A supplier on a counter row is ignored, as in the single form.
          MaterialSheetLine(
              materialType: 'Sand',
              amount: 8000,
              counter: true,
              supplierId: ali.id,
              paidFrom: Accounts.cash),
        ],
      );

      expect(res.ok, isTrue);
      expect(res.saved, 3);
      expect(await ledger.supplierPayableBalance(ali.id), 120000);
      expect(await ledger.accountBalance(Accounts.cash.id), -10500);
      expect(
          await ledger.accountBalance(Accounts.materialCosts.id,
              projectId: projectId),
          130500);

      final inv = await entities.materialInventory(projectId: projectId);
      expect(inv, hasLength(3));
      final cement = inv.firstWhere((m) => m.materialType == 'Cement');
      expect(cement.quantity, 100);
      expect(cement.supplierId, ali.id);
      expect(cement.transactionId, res.transactionIds[0]);
      final sand = inv.firstWhere((m) => m.materialType == 'Sand');
      expect(sand.supplierId, isNull);

      final entries = await ledger.allEntries();
      final cementDr = entries.firstWhere((e) =>
          e.transactionId == res.transactionIds[0] &&
          e.accountId == Accounts.materialCosts.id);
      expect(cementDr.description, 'Cement · 100 bag · @ Rs 1200/bag · slab');
      expect(cementDr.createdAt.toLocal().day, 9);
    });

    test('an invalid row stops the sheet before anything is posted', () async {
      final ali = await entities.createSupplier(name: 'Ali Traders');
      final res = await svc.postMaterialSheet(
        projectId: projectId,
        date: DateTime.now(),
        lines: [
          MaterialSheetLine(
              materialType: 'Cement', amount: 1000, supplierId: ali.id),
          // Counter purchase with no wallet.
          const MaterialSheetLine(
              materialType: 'Nails', amount: 500, counter: true),
        ],
      );
      expect(res.ok, isFalse);
      expect(res.saved, 0);
      expect(res.failedIndex, 1);
      expect(await ledger.allEntries(), isEmpty);
    });

    test('labour sheet: paid row settles the same sheet\'s credit first',
        () async {
      final rafiq = await entities.createSupplier(
          name: 'Rafiq', category: SupplierCategory.labor);
      final res = await svc.postLabourSheet(
        projectId: projectId,
        date: DateTime(2026, 12, 9, 17),
        lines: [
          LabourSheetLine(
              supplierId: rafiq.id,
              amount: 16000,
              labourType: 'Mason',
              workers: 4),
          LabourSheetLine(
              supplierId: rafiq.id,
              amount: 10000,
              paid: true,
              paidFrom: Accounts.cash),
        ],
      );

      expect(res.ok, isTrue);
      // Wages owed 16,000, 10,000 of it paid: 6,000 still owed, and the
      // labour cost is 16,000, not 26,000 (no double count).
      expect(await ledger.supplierPayableBalance(rafiq.id), 6000);
      expect(
          await ledger.accountBalance(Accounts.labourCosts.id,
              projectId: projectId),
          16000);
      expect(await ledger.accountBalance(Accounts.cash.id), -10000);
    });

    test('labour sheet: paid row with nothing owed books labour cost',
        () async {
      final rafiq = await entities.createSupplier(name: 'Rafiq');
      final res = await svc.postLabourSheet(
        projectId: projectId,
        date: DateTime.now(),
        lines: [
          LabourSheetLine(
              supplierId: rafiq.id,
              amount: 3000,
              paid: true,
              paidFrom: Accounts.cash),
        ],
      );
      expect(res.ok, isTrue);
      expect(await ledger.supplierPayableBalance(rafiq.id), 0);
      expect(
          await ledger.accountBalance(Accounts.labourCosts.id,
              projectId: projectId),
          3000);
    });
  });

  group('sheet screen', () {
    final now = DateTime(2026, 12, 1);
    final project = Project(
      id: 'p1',
      name: 'Gulberg House',
      createdAt: now,
    );
    final supplier = Party(
        id: 's1',
        name: 'Ali Traders',
        createdAt: now,
        category: SupplierCategory.material);
    final cement = MaterialTypeDef(
        id: 'm1',
        name: 'Cement',
        isBuiltin: true,
        sortOrder: 0,
        createdAt: now,
        uom: 'bag');

    Future<void> pumpSheet(WidgetTester tester, ExpenseSheetKind kind) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(ProviderScope(
        overrides: [
          activeProjectsProvider.overrideWith((ref) async => [project]),
          suppliersProvider.overrideWith((ref) async => [supplier]),
          cashLikeAccountsProvider
              .overrideWith((ref) async => Accounts.systemCashLike),
          materialTypesProvider.overrideWith((ref) async => [cement]),
          labourTypesProvider
              .overrideWith((ref) async => const <LabourTypeDef>[]),
        ],
        child: MaterialApp(home: ExpenseSheetScreen(kind: kind)),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('material sheet shows the grid columns', (tester) async {
      await pumpSheet(tester, ExpenseSheetKind.material);
      for (final h in [
        'Supplier',
        'Material',
        'Qty',
        'Amount',
        'Payment',
        'Memo',
      ]) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
      expect(find.byType(Checkbox), findsOneWidget);
    });

    testWidgets('labour sheet relabels its columns', (tester) async {
      await pumpSheet(tester, ExpenseSheetKind.labour);
      for (final h in ['Labour Provider', 'Labour Type', 'Workers', 'Payment']) {
        expect(find.text(h), findsOneWidget, reason: h);
      }
    });

    testWidgets('rows are only added with Add row, never implicitly',
        (tester) async {
      await pumpSheet(tester, ExpenseSheetKind.material);
      expect(find.byType(Checkbox), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextFormField, '0'), '2500');
      await tester.pump();
      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();

      expect(find.byType(Checkbox), findsOneWidget,
          reason: 'typing and ticking Cash must not append a row');
      expect(find.text('Save all (1)'), findsOneWidget);

      await tester.tap(find.text('Add row'));
      await tester.pump();
      expect(find.byType(Checkbox), findsNWidgets(2));
    });

    testWidgets('rows start on credit; ticking Cash shows the wallet picker',
        (tester) async {
      await pumpSheet(tester, ExpenseSheetKind.material);
      expect(tester.widget<Checkbox>(find.byType(Checkbox).first).value,
          isFalse);
      expect(find.byType(DropdownMenu<Account>), findsNothing,
          reason: 'no wallet picker until Cash is ticked');
      expect(find.text('On credit'), findsOneWidget);

      await tester.tap(find.byType(Checkbox).first);
      await tester.pump();

      final wallet = tester.widget<DropdownMenu<Account>>(
          find.byType(DropdownMenu<Account>).first);
      expect(wallet.enabled, isTrue);

      final supplierMenu = tester.widget<DropdownMenu<String>>(
          find.byType(DropdownMenu<String>).at(1));
      expect(supplierMenu.enabled, isFalse,
          reason: 'counter purchases have no supplier');
    });

    testWidgets('end to end: fill two rows, save, ledger matches, rows clear',
        (tester) async {
      tester.view.physicalSize = const Size(1400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // sqflite_ffi answers on a real isolate: let real time pass, then
      // flush the fake-async microtasks those answers scheduled.
      Future<void> settle([int rounds = 15]) async {
        for (var i = 0; i < rounds; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump();
        }
      }

      late Database db;
      late LedgerRepository ledger;
      late EntityRepository entities;
      late String supplierId;
      late String projectId;
      await tester.runAsync(() async {
        db = await openDatabase(
          inMemoryDatabasePath,
          version: 23,
          onCreate: (d, v) async => LocalDb.instance.applySchemaForTests(d),
        );
        ledger = LedgerRepository(db);
        entities = EntityRepository(db);
        projectId = (await entities.createProject(
                name: 'Gulberg House'))
            .id;
        supplierId = (await entities.createSupplier(
                name: 'Ali Traders', category: SupplierCategory.material))
            .id;
        await entities.addMaterialType('Cement Bags', uom: 'bag');
      });
      addTearDown(() => tester.runAsync(db.close));

      await tester.pumpWidget(ProviderScope(
        overrides: [
          dbProvider.overrideWith((ref) async => db),
          // The real SyncService, without start(); syncNow() is a no-op when
          // Supabase isn't configured (as in tests).
          syncServiceFutureProvider
              .overrideWith((ref) async => SyncService(ledger, entities)),
        ],
        child: const MaterialApp(
            home: ExpenseSheetScreen(kind: ExpenseSheetKind.material)),
      ));
      await settle();

      Future<void> choose(Finder menu, String option) async {
        await tester.tap(menu);
        await tester.pumpAndSettle();
        await tester.tap(find.text(option).last);
        await tester.pumpAndSettle();
      }

      // DropdownMenu<String> order: project, then supplier + material per row.
      Finder strMenu(int i) => find.byType(DropdownMenu<String>).at(i);
      // TextFormField order per row: qty, amount, memo.
      Finder field(int row, int col) =>
          find.byType(TextFormField).at(row * 3 + col);

      await choose(strMenu(0), 'Gulberg House');

      // Row 1: credit buy from Ali, 100 bags for 120,000.
      await choose(strMenu(1), 'Ali Traders');
      await choose(strMenu(2), 'Cement Bags');
      await tester.enterText(field(0, 2), 'slab');
      await tester.enterText(field(0, 0), '100');
      await tester.enterText(field(0, 1), '120000');
      await tester.pump();

      // Row 2: counter purchase paid from Cash.
      await tester.tap(find.text('Add row'));
      await tester.pump();
      await tester.tap(find.byType(Checkbox).at(1));
      await tester.pump();
      await choose(strMenu(4), 'Cement Bags');
      await tester.enterText(field(1, 1), '2500');
      await tester.pump();

      expect(find.text('Save all (2)'), findsOneWidget);
      await tester.tap(find.text('Save all (2)'));
      await settle(30);

      expect(find.textContaining('Saved 2 entries'), findsOneWidget);
      // Only the fresh trailing blank row is left.
      expect(find.byType(Checkbox), findsOneWidget);

      await tester.runAsync(() async {
        expect(await ledger.supplierPayableBalance(supplierId), 120000);
        expect(await ledger.accountBalance(Accounts.cash.id), -2500);
        expect(
            await ledger.accountBalance(Accounts.materialCosts.id,
                projectId: projectId),
            122500);
        final inv = await entities.materialInventory(projectId: projectId);
        expect(inv, hasLength(2));
        final credit = inv.firstWhere((m) => m.supplierId == supplierId);
        expect(credit.quantity, 100);
        expect(inv.where((m) => m.supplierId == null), hasLength(1));
      });
    });

    testWidgets('saving with a started-but-incomplete row is blocked',
        (tester) async {
      await pumpSheet(tester, ExpenseSheetKind.material);
      await tester.enterText(find.widgetWithText(TextFormField, '0'), '2500');
      await tester.pump();
      await tester.tap(find.text('Save all (1)'));
      await tester.pump();
      expect(find.text('Fix the highlighted fields first.'), findsOneWidget);
      expect(find.text('Required'), findsWidgets);
    });
  });
}
