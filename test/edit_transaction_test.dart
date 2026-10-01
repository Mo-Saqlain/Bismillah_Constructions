import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/db/local_db.dart';
import 'package:bismillah_constructions/shared/data/models/change_log.dart';
import 'package:bismillah_constructions/shared/data/models/project.dart';
import 'package:bismillah_constructions/shared/data/repositories/entity_repository.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Database db;
  late EntityRepository entityRepo;
  late LedgerRepository ledgerRepo;

  setUp(() async {
    db = await openDatabase(
      inMemoryDatabasePath,
      version: 22,
      onCreate: (d, v) async {
        await LocalDb.instance.applySchemaForTests(d);
      },
    );
    entityRepo = EntityRepository(db);
    ledgerRepo = LedgerRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('Editing material buy updates ledger, supplier balance, and inventory rate', () async {
    final project = await entityRepo.createProject(
      name: 'Alpha Tower',
      model: ProjectModel.withMaterial,
      budget: 5000000,
    );
    final supplier = await entityRepo.createSupplier(name: 'Best Cement Co');

    // 1. Post initial Material Buy: 45,000 for 100 bags
    final initialDate = DateTime(2026, 8, 10, 10, 0);
    final txnId = await ledgerRepo.postMaterialBuy(
      amount: 45000,
      projectId: project.id,
      supplierId: supplier.id,
      description: 'Cement · 100 bag · @ Rs 450/bag',
      createdAt: initialDate,
    );

    await entityRepo.logMaterialPurchase(
      projectId: project.id,
      supplierId: supplier.id,
      transactionId: txnId,
      materialType: 'Cement',
      price: 45000,
      quantity: 100,
      unit: MaterialUnit.bag,
      createdAt: initialDate,
    );

    // Verify initial balance & cost
    expect(await ledgerRepo.supplierPayableBalance(supplier.id), equals(45000.0));
    var matItem = await ledgerRepo.materialItemForTransaction(txnId);
    expect(matItem, isNotNull);
    expect(matItem!.totalCost, equals(45000.0));
    expect(matItem.quantity, equals(100.0));
    expect(matItem.rate, equals(450.0));

    // 2. Edit transaction: accountant corrected amount to 60,000, qty 120 bags, date 5 days earlier
    final newDate = DateTime(2026, 8, 5, 9, 30);
    await ledgerRepo.updateTransaction(
      transactionId: txnId,
      debitAccount: Accounts.materialCosts,
      creditAccount: Accounts.supplierPayables,
      amount: 60000,
      projectId: project.id,
      supplierId: supplier.id,
      description: 'Cement · 120 bag · @ Rs 500/bag · Corrected',
      createdAt: newDate,
      materialType: 'Cement',
      quantity: 120,
      unit: MaterialUnit.bag,
    );

    // 3. Verify ledgers, reports & inventory updated with zero corruption
    expect(await ledgerRepo.supplierPayableBalance(supplier.id), equals(60000.0));

    final entries = await ledgerRepo.entriesForTransaction(txnId);
    expect(entries.length, equals(2));
    final dr = entries.firstWhere((e) => e.debit > 0);
    expect(dr.debit, equals(60000.0));
    expect(dr.createdAt.year, equals(2026));
    expect(dr.createdAt.month, equals(8));
    expect(dr.createdAt.day, equals(5));

    matItem = await ledgerRepo.materialItemForTransaction(txnId);
    expect(matItem, isNotNull);
    expect(matItem!.totalCost, equals(60000.0));
    expect(matItem.quantity, equals(120.0));
    expect(matItem.rate, equals(500.0));

    // Verify audit log recorded edit action
    final logs = await db.query('change_log', where: 'action = ?', whereArgs: [ChangeAction.edit.name]);
    expect(logs, isNotEmpty);
    expect(logs.first['entity_id'], equals(txnId));
  });

  test('Editing labour credit updates worker balance and project cost', () async {
    final project = await entityRepo.createProject(
      name: 'Beta Plaza',
      model: ProjectModel.labourRate,
    );
    final worker = await entityRepo.createSupplier(
      name: 'Master Ali',
      category: SupplierCategory.labor,
    );

    final txnId = await ledgerRepo.postLabourCredit(
      amount: 30000,
      projectId: project.id,
      supplierId: worker.id,
      description: 'Brickwork phase 1',
    );

    expect(await ledgerRepo.supplierPayableBalance(worker.id), equals(30000.0));

    // Edit amount to 35,000
    await ledgerRepo.updateTransaction(
      transactionId: txnId,
      debitAccount: Accounts.labourCosts,
      creditAccount: Accounts.supplierPayables,
      amount: 35000,
      projectId: project.id,
      supplierId: worker.id,
      description: 'Brickwork phase 1 - revised area',
    );

    expect(await ledgerRepo.supplierPayableBalance(worker.id), equals(35000.0));
  });

  test('Editing supplier payment updates remaining payables position', () async {
    final supplier = await entityRepo.createSupplier(name: 'Steel Traders');

    // Supplier credit 100,000
    await ledgerRepo.postSupplierOpeningBalance(
      supplierId: supplier.id,
      amount: 100000,
    );

    // Supplier payment of 40,000
    final payTxnId = await ledgerRepo.postSupplierPay(
      amount: 40000,
      supplierId: supplier.id,
      paidFrom: Accounts.cash,
      description: 'Cash payment',
    );

    expect(await ledgerRepo.supplierPayableBalance(supplier.id), equals(60000.0));

    // Accountant realized payment was actually 50,000
    await ledgerRepo.updateTransaction(
      transactionId: payTxnId,
      debitAccount: Accounts.supplierPayables,
      creditAccount: Accounts.cash,
      amount: 50000,
      supplierId: supplier.id,
      description: 'Cash payment corrected',
    );

    // 100,000 - 50,000 = 50,000 remaining
    expect(await ledgerRepo.supplierPayableBalance(supplier.id), equals(50000.0));
  });
}
