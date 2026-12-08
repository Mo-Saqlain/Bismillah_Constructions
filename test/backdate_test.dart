import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/db/local_db.dart';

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

  test('Backdated transaction records correct custom createdAt timestamp', () async {
    final project = await entityRepo.createProject(
      name: 'Old Plaza',
      model: ProjectModel.withMaterial,
      budget: 1000000,
    );
    final supplier = await entityRepo.createSupplier(name: 'Past Cement');

    // Post a backdated material buy for August 15, 2026
    final backdate = DateTime(2026, 8, 15, 10, 30);
    final txnId = await ledgerRepo.postMaterialBuy(
      amount: 45000,
      projectId: project.id,
      supplierId: supplier.id,
      description: 'Backdated Cement Buy',
      createdAt: backdate,
    );

    final entries = await ledgerRepo.allEntries();
    expect(entries, isNotEmpty);
    final match = entries.firstWhere((e) => e.transactionId == txnId);
    expect(match.createdAt.year, equals(2026));
    expect(match.createdAt.month, equals(8));
    expect(match.createdAt.day, equals(15));
  });

  test('Backdated supplier advance payment before bill settles payable in aging', () async {
    final project = await entityRepo.createProject(
      name: 'Skyline Plaza',
      model: ProjectModel.withMaterial,
      budget: 1000000,
    );
    final supplier = await entityRepo.createSupplier(name: 'Apex Steel');

    // 1. Advance payment of 50,000 made on August 1st
    await ledgerRepo.postSupplierPay(
      amount: 50000,
      supplierId: supplier.id,
      paidFrom: Accounts.cash,
      description: 'Advance payment',
      createdAt: DateTime(2026, 8, 1, 10, 0),
    );

    // 2. Backdated bill of 50,000 received on August 10th
    await ledgerRepo.postMaterialBuy(
      amount: 50000,
      projectId: project.id,
      supplierId: supplier.id,
      description: 'Steel delivery',
      createdAt: DateTime(2026, 8, 10, 10, 0),
    );

    // Total payable balance is 0 (50k bill - 50k payment)
    final bal = await ledgerRepo.supplierPayableBalance(supplier.id);
    expect(bal, equals(0.0));

    // Payables aging report should show 0 outstanding for Apex Steel!
    final agingReport = await ledgerRepo.aging(partyAccountId: Accounts.supplierPayables.id);
    expect(agingReport.grandTotal, equals(0.0));
  });

  test('Backdated transaction moves project opening balance to precede it', () async {
    final project = await entityRepo.createProject(
      name: 'Sunrise Residency',
      model: ProjectModel.withMaterial,
      budget: 2000000,
    );

    // Initial opening balance entered today: -100,000 (project owes us)
    await ledgerRepo.postProjectOpeningBalance(
      projectId: project.id,
      amount: -100000,
    );

    // Backdate a material buy to August 1, 2026
    final backdate = DateTime(2026, 8, 1, 12, 0);
    await ledgerRepo.postMaterialBuy(
      amount: 25000,
      projectId: project.id,
      supplierId: (await entityRepo.createSupplier(name: 'Sand Quarry')).id,
      createdAt: backdate,
    );

    // Opening balance must now precede the backdated material buy!
    final entries = await ledgerRepo.entriesForProject(project.id);

    expect(entries.first.description, contains('Opening balance'));
    expect(entries.first.createdAt.isBefore(entries[1].createdAt), isTrue);
  });

  test('Backdated transaction moves supplier opening balance to precede it', () async {
    final supplier = await entityRepo.createSupplier(name: 'National Blocks');

    // Initial opening balance: 75,000
    await ledgerRepo.postSupplierOpeningBalance(
      supplierId: supplier.id,
      amount: 75000,
    );

    // Backdate a payment to July 15, 2026
    final backdate = DateTime(2026, 7, 15, 11, 0);
    await ledgerRepo.postSupplierPay(
      amount: 20000,
      supplierId: supplier.id,
      paidFrom: Accounts.cash,
      createdAt: backdate,
    );

    // In supplier ledger, opening balance must be the first entry!
    final all = await ledgerRepo.entriesForSupplier(supplier.id);
    final entries = all.where((r) => r.accountId == Accounts.supplierPayables.id).toList();

    expect(entries.length, equals(2));
    expect(entries.first.description, contains('Opening balance'));
    expect(entries.first.createdAt.isBefore(entries[1].createdAt), isTrue);
  });

  test('Backdating moves BOTH legs of a wallet opening balance', () async {
    await ledgerRepo.setBankOpeningBalance(
      bankAccount: Accounts.cash,
      amount: 50000,
      createdAt: DateTime(2026, 9, 1),
    );
    final project = await entityRepo.createProject(
      name: 'Wallet backdate',
      model: ProjectModel.withMaterial,
      budget: 100000,
    );
    await ledgerRepo.postReceiveFromProject(
      amount: 1000,
      projectId: project.id,
      receivedInto: Accounts.cash,
      createdAt: DateTime(2026, 8, 1),
    );

    final rows = await db.query('journal_entries',
        where: "description = 'Opening balance' AND is_deleted = 0");
    expect(rows, hasLength(2));
    final dates = rows.map((r) => r['created_at']).toSet();
    expect(dates, hasLength(1),
        reason: 'wallet and equity legs must share one date');
    expect(DateTime.parse(dates.single as String)
        .isBefore(DateTime(2026, 8, 1).toUtc()), isTrue);
  });

  test('Replacing an opening balance soft-deletes the old one (sync-safe)',
      () async {
    final supplier = await entityRepo.createSupplier(name: 'OB Supplier');
    await ledgerRepo.setSupplierOpeningBalance(
        supplierId: supplier.id, amount: 1000);
    await ledgerRepo.setSupplierOpeningBalance(
        supplierId: supplier.id, amount: 2500);

    final all = await db.query('journal_entries',
        where: "supplier_id = ? AND description LIKE 'Opening balance%'",
        whereArgs: [supplier.id]);
    // Old pair kept as a tombstone so the deletion propagates on sync.
    expect(all.where((r) => r['is_deleted'] == 1), hasLength(2));
    expect(all.where((r) => r['is_deleted'] == 0), hasLength(2));
    expect(await ledgerRepo.supplierPayableBalance(supplier.id), 2500);
  });

  test('Audit timestamp of a backdated post is when it was recorded',
      () async {
    final project = await entityRepo.createProject(
      name: 'Audit time',
      model: ProjectModel.withMaterial,
      budget: 1000,
    );
    final before = DateTime.now().toUtc().subtract(const Duration(seconds: 1));
    final txnId = await ledgerRepo.postReceiveFromProject(
      amount: 100,
      projectId: project.id,
      receivedInto: Accounts.cash,
      createdAt: DateTime(2025, 1, 1),
    );
    final log = await db.query('change_log',
        where: 'entity_id = ?', whereArgs: [txnId]);
    expect(log, hasLength(1));
    expect(DateTime.parse(log.single['timestamp'] as String).isAfter(before),
        isTrue);
  });

  test('Editing without a date keeps the original transaction date', () async {
    final project = await entityRepo.createProject(
      name: 'Edit date',
      model: ProjectModel.withMaterial,
      budget: 1000,
    );
    final original = DateTime.utc(2026, 3, 10, 12);
    final txnId = await ledgerRepo.postReceiveFromProject(
      amount: 100,
      projectId: project.id,
      receivedInto: Accounts.cash,
      createdAt: original,
    );
    await ledgerRepo.updateTransaction(
      transactionId: txnId,
      debitAccount: Accounts.cash,
      creditAccount: Accounts.projectRevenue,
      amount: 150,
      projectId: project.id,
    );
    final rows = await ledgerRepo.entriesForTransaction(txnId);
    expect(rows.every((e) => e.createdAt.isAtSameMomentAs(original)), isTrue);
  });
}
