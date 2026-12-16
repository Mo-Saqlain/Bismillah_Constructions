import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/core/txn_memo.dart';
import 'package:bismillah_constructions/shared/data/db/local_db.dart';
import 'package:bismillah_constructions/shared/data/repositories/entity_repository.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';
import 'package:bismillah_constructions/shared/data/services/expense_sheet_service.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database db;
  late EntityRepository entities;
  late LedgerRepository ledger;
  late ExpenseSheetService sheet;
  late String projectId;
  late String supplierId;

  setUp(() async {
    db = await openDatabase(
      inMemoryDatabasePath,
      version: 24,
      onCreate: (d, v) async => LocalDb.instance.applySchemaForTests(d),
    );
    entities = EntityRepository(db);
    ledger = LedgerRepository(db);
    sheet = ExpenseSheetService(ledger, entities);
    projectId = (await entities.createProject(name: 'Atif House')).id;
    supplierId = (await entities.createSupplier(name: 'Ali Traders')).id;
  });

  tearDown(() => db.close());

  Future<int?> numberOf(String txnId) async =>
      (await ledger.entriesForTransaction(txnId)).first.voucherNo;

  test('every transaction gets the next number, on both legs', () async {
    final a = await ledger.postReceiveFromProject(
        amount: 100000, projectId: projectId, receivedInto: Accounts.cash);
    final b = await ledger.postSupplierPay(
        amount: 5000, supplierId: supplierId, paidFrom: Accounts.cash);
    final c = await ledger.postPersonalDraw(
        amount: 700, paidFrom: Accounts.cash);
    expect(await numberOf(a), 1);
    expect(await numberOf(b), 2);
    expect(await numberOf(c), 3);
    for (final id in [a, b, c]) {
      final legs = await ledger.entriesForTransaction(id);
      expect(legs, hasLength(2));
      expect(legs.map((e) => e.voucherNo).toSet(), hasLength(1));
    }
  });

  test('editing keeps the number; deleting leaves a gap, never reused',
      () async {
    final a = await ledger.postSupplierPay(
        amount: 5000, supplierId: supplierId, paidFrom: Accounts.cash);
    final b = await ledger.postSupplierPay(
        amount: 6000, supplierId: supplierId, paidFrom: Accounts.cash);
    await ledger.updateTransaction(
      transactionId: a,
      debitAccount: Accounts.supplierPayables,
      creditAccount: Accounts.cash,
      amount: 5500,
      supplierId: supplierId,
    );
    expect(await numberOf(a), 1);

    await ledger.softDeleteTransaction(b);
    final c = await ledger.postSupplierPay(
        amount: 1000, supplierId: supplierId, paidFrom: Accounts.cash);
    expect(await numberOf(c), 3);
  });

  test('a reversal is numbered too', () async {
    final a = await ledger.postSupplierPay(
        amount: 5000, supplierId: supplierId, paidFrom: Accounts.cash);
    final r = await ledger.postReversal(a);
    expect(await numberOf(r), 2);
    final index = await ledger.voucherIndex();
    expect(index.singleWhere((t) => t.transactionId == r).isReversal, isTrue);
  });

  test('voucher index sorts by number and tells the forms apart', () async {
    await ledger.postSupplierOpeningBalance(
        supplierId: supplierId, amount: 20000);
    final buy = await ledger.postMaterialBuy(
        amount: 9000, projectId: projectId, supplierId: supplierId);
    final counter = await ledger.postMaterialCounter(
        amount: 400, projectId: projectId, paidFrom: Accounts.cash);
    final pay = await ledger.postSupplierPay(
        amount: 5000, supplierId: supplierId, paidFrom: Accounts.cash);

    final index = await ledger.voucherIndex();
    expect(index.map((t) => t.voucherNo), [1, 2, 3, 4]);
    expect(index.first.isOpening, isTrue);
    expect(index.first.hasForm, isFalse);
    final byId = {for (final t in index) t.transactionId: t};
    expect(byId[buy]!.kind, TxnKind.materialBuy);
    // Counter purchases open in the Material Buy form too.
    expect(byId[counter]!.kind, TxnKind.materialBuy);
    expect(byId[pay]!.kind, TxnKind.supplierPay);
  });

  group('material sheet', () {
    test('one save is one number for every row', () async {
      final res = await sheet.postMaterialSheet(
        projectId: projectId,
        date: DateTime(2026, 12, 10, 9),
        lines: [
          MaterialSheetLine(
              materialType: 'Cement', amount: 1000, supplierId: supplierId),
          MaterialSheetLine(
              materialType: 'Bricks', amount: 2000, supplierId: supplierId),
          const MaterialSheetLine(
              materialType: 'Own Labour',
              amount: 300,
              counter: true,
              paidFrom: Accounts.cash),
        ],
      );
      expect(res.ok, isTrue);
      expect(res.voucherNo, 1);
      for (final id in res.transactionIds) {
        expect(await numberOf(id), 1);
      }
      final next = await ledger.postSupplierPay(
          amount: 10, supplierId: supplierId, paidFrom: Accounts.cash);
      expect(await numberOf(next), 2);
    });

    test('editing a saved sheet updates, removes and adds under its number',
        () async {
      final first = await sheet.postMaterialSheet(
        projectId: projectId,
        date: DateTime(2026, 12, 10, 9),
        lines: [
          MaterialSheetLine(
              materialType: 'Cement',
              uom: 'bag',
              amount: 1000,
              quantity: 2,
              supplierId: supplierId,
              memo: 'slab'),
          MaterialSheetLine(
              materialType: 'Bricks', amount: 2000, supplierId: supplierId),
        ],
      );
      // Something else is recorded in between.
      await ledger.postSupplierPay(
          amount: 10, supplierId: supplierId, paidFrom: Accounts.cash);

      final [cementId, bricksId] = first.transactionIds;
      final edit = await sheet.postMaterialSheet(
        projectId: projectId,
        date: DateTime(2026, 12, 10, 9),
        voucherId: first.voucherId,
        removedTransactionIds: [bricksId],
        unchangedLines: const {},
        lines: [
          MaterialSheetLine(
              materialType: 'Cement',
              uom: 'bag',
              amount: 1500,
              quantity: 3,
              supplierId: supplierId,
              memo: 'slab',
              transactionId: cementId),
          MaterialSheetLine(
              materialType: 'Sarya', amount: 4000, supplierId: supplierId),
        ],
      );
      expect(edit.ok, isTrue);
      expect(edit.voucherNo, 1);
      expect(edit.transactionIds.first, cementId);
      expect(await numberOf(edit.transactionIds[1]), 1,
          reason: 'a row added to sheet No. 1 joins No. 1');

      // 1500 cement + 4000 sarya; bricks deleted; supplier payment 10.
      expect(await ledger.supplierPayableBalance(supplierId), 5490);
      final bricks = await ledger.entriesForTransaction(bricksId);
      expect(bricks.every((e) => e.deleted), isTrue);
      final cement = await ledger.materialItemForTransaction(cementId);
      expect(cement!.quantity, 3);
      expect((await ledger.entriesForTransaction(cementId)).first.description,
          'Cement · 3 bag · @ Rs 500/bag · slab');
    });

    test('a retry after a partial failure joins the same number', () async {
      final res = await sheet.postMaterialSheet(
        projectId: projectId,
        date: DateTime(2026, 12, 10, 9),
        lines: [
          MaterialSheetLine(
              materialType: 'Cement', amount: 1000, supplierId: supplierId),
        ],
      );
      final retry = await sheet.postMaterialSheet(
        projectId: projectId,
        date: DateTime(2026, 12, 10, 9),
        voucherId: res.voucherId,
        unchangedLines: const {0},
        lines: [
          MaterialSheetLine(
              materialType: 'Cement',
              amount: 1000,
              supplierId: supplierId,
              transactionId: res.transactionIds.single),
          MaterialSheetLine(
              materialType: 'Bricks', amount: 2000, supplierId: supplierId),
        ],
      );
      expect(retry.voucherNo, res.voucherNo);
      expect(await ledger.supplierPayableBalance(supplierId), 3000,
          reason: 'the saved row is not posted twice');
    });
  });

  test('upgrade numbering follows ledger order', () async {
    final late = await ledger.postSupplierPay(
        amount: 1,
        supplierId: supplierId,
        paidFrom: Accounts.cash,
        createdAt: DateTime(2026, 5, 2));
    final early = await ledger.postSupplierPay(
        amount: 2,
        supplierId: supplierId,
        paidFrom: Accounts.cash,
        createdAt: DateTime(2026, 5, 1));
    // As a database from before v24 has them.
    await db.update('journal_entries', {'voucher_no': null, 'voucher_id': null});
    await LocalDb.backfillVoucherNumbers(db);
    expect(await numberOf(early), 1);
    expect(await numberOf(late), 2);
    expect((await ledger.entriesForTransaction(late)).first.voucherId, late);
  });

  test('a number handed out on two devices is repaired the same way',
      () async {
    final a = await ledger.postSupplierPay(
        amount: 1, supplierId: supplierId, paidFrom: Accounts.cash);
    final b = await ledger.postSupplierPay(
        amount: 2, supplierId: supplierId, paidFrom: Accounts.cash);
    // Another device's transaction arrives by sync carrying No. 2 too.
    await db.update('journal_entries', {'voucher_no': 2},
        where: 'transaction_id = ?', whereArgs: [a]);
    expect(await ledger.repairVoucherNumbers(), 1);

    final numbers = {await numberOf(a), await numberOf(b)};
    expect(numbers, {2, 3});
    final keeper = ([a, b]..sort()).first;
    expect(await numberOf(keeper), 2,
        reason: 'the smaller voucher id keeps the number on every device');
    expect(await ledger.repairVoucherNumbers(), 0);
  });

  test('a material memo gives back only the note the operator typed', () {
    String? note(String memo, {double? qty}) => materialNoteFromMemo(memo,
        materialType: 'Cement', uom: 'bag', amount: 1000, quantity: qty);
    expect(note('Cement · 2 bag · @ Rs 500/bag · slab', qty: 2), 'slab');
    expect(note('Cement · 2 bag · @ Rs 500/bag', qty: 2), isNull);
    expect(note('Cement'), isNull);
    expect(note('Cement · for the roof'), 'for the roof');
    expect(note('Bought at the market'), 'Bought at the market');
  });

  test('a user wallet reads by its name, not its id, archived ones too',
      () async {
    final meezan = await entities.createBank(name: 'Meezan Wallet');
    expect(Accounts.byId(meezan.id).name, isNot('Meezan Wallet'),
        reason: 'the fixed chart alone does not know user wallets');
    final container = ProviderContainer(
        overrides: [dbProvider.overrideWith((ref) async => db)]);
    addTearDown(container.dispose);
    await container.read(walletNamesProvider.future);
    expect(Accounts.byId(meezan.id).name, 'Meezan Wallet');
    expect(Accounts.byId(Accounts.cash.id).name, Accounts.cash.name);
  });
}
