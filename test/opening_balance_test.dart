import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/db/local_db.dart';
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

  test('Supplier positive opening balance creates payable balance (we owe supplier)', () async {
    final supplier = await entityRepo.createSupplier(name: 'ABC Cement');

    // Positive 25,000 opening balance => We owe ABC Cement 25,000
    await ledgerRepo.postSupplierOpeningBalance(
      supplierId: supplier.id,
      amount: 25000,
    );

    final balance = await ledgerRepo.supplierPayableBalance(supplier.id);
    expect(balance, equals(25000));

    final fetched = await ledgerRepo.getSupplierOpeningBalance(supplier.id);
    expect(fetched, equals(25000));
  });

  test('Supplier negative opening balance creates credit balance (advance paid)', () async {
    final supplier = await entityRepo.createSupplier(name: 'XYZ Steel');

    // Negative -10,000 opening balance => We gave advance of 10,000 to XYZ Steel
    await ledgerRepo.postSupplierOpeningBalance(
      supplierId: supplier.id,
      amount: -10000,
    );

    final balance = await ledgerRepo.supplierPayableBalance(supplier.id);
    expect(balance, equals(-10000));

    final fetched = await ledgerRepo.getSupplierOpeningBalance(supplier.id);
    expect(fetched, equals(-10000));
  });

  test('Supplier editing opening balance replaces old entry cleanly without duplicates', () async {
    final supplier = await entityRepo.createSupplier(name: 'Hardware Hub');

    await ledgerRepo.postSupplierOpeningBalance(
      supplierId: supplier.id,
      amount: 20000,
    );
    expect(await ledgerRepo.supplierPayableBalance(supplier.id), equals(20000));

    // Update to 35,000
    await ledgerRepo.setSupplierOpeningBalance(
      supplierId: supplier.id,
      amount: 35000,
    );
    expect(await ledgerRepo.supplierPayableBalance(supplier.id), equals(35000));
    expect(await ledgerRepo.getSupplierOpeningBalance(supplier.id), equals(35000));

    // Clear opening balance (0)
    await ledgerRepo.setSupplierOpeningBalance(
      supplierId: supplier.id,
      amount: 0,
    );
    expect(await ledgerRepo.supplierPayableBalance(supplier.id), equals(0));
    expect(await ledgerRepo.getSupplierOpeningBalance(supplier.id), isNull);
  });

  test('Project negative opening balance means project owes us (shows in receivables)', () async {
    final project = await entityRepo.createProject(
      name: 'Site A Plaza',
      model: ProjectModel.withMaterial,
      budget: 500000,
    );

    // Negative -50,000 opening balance => Project owes us 50,000 (Receivable)
    await ledgerRepo.postProjectOpeningBalance(
      projectId: project.id,
      amount: -50000,
    );

    final snap = await ledgerRepo.projectSnapshot(project.id);
    expect(snap.spent, equals(50000));
    expect(snap.received, equals(0));

    final aging = await ledgerRepo.agingProjectReceivables();
    expect(aging.lines.any((l) => l.partyId == project.id), isTrue);
    expect(aging.lines.firstWhere((l) => l.partyId == project.id).total, equals(50000));

    final fetched = await ledgerRepo.getProjectOpeningBalance(project.id);
    expect(fetched, equals(-50000));
  });

  test('Project positive opening balance means customer advance/surplus (not in receivables)', () async {
    final project = await entityRepo.createProject(
      name: 'Villa B',
      model: ProjectModel.withMaterial,
      budget: 1000000,
    );

    // Positive 150,000 opening balance => Customer advance surplus
    await ledgerRepo.postProjectOpeningBalance(
      projectId: project.id,
      amount: 150000,
    );

    final snap = await ledgerRepo.projectSnapshot(project.id);
    expect(snap.received, equals(150000));
    expect(snap.spent, equals(0));
    expect(snap.customerDeposit, equals(150000));

    final aging = await ledgerRepo.agingProjectReceivables();
    expect(aging.lines.any((l) => l.partyId == project.id), isFalse);

    final fetched = await ledgerRepo.getProjectOpeningBalance(project.id);
    expect(fetched, equals(150000));
  });

  test('Project editing opening balance replaces old entry cleanly without duplicates', () async {
    final project = await entityRepo.createProject(
      name: 'Residency C',
      model: ProjectModel.withMaterial,
      budget: 800000,
    );

    // Initial opening: -30,000 (project owes us)
    await ledgerRepo.postProjectOpeningBalance(
      projectId: project.id,
      amount: -30000,
    );
    expect(await ledgerRepo.getProjectOpeningBalance(project.id), equals(-30000));

    // Edit to +40,000 (changed to surplus)
    await ledgerRepo.setProjectOpeningBalance(
      projectId: project.id,
      amount: 40000,
    );
    expect(await ledgerRepo.getProjectOpeningBalance(project.id), equals(40000));
    var snap = await ledgerRepo.projectSnapshot(project.id);
    expect(snap.spent, equals(0));
    expect(snap.received, equals(40000));

    // Clear opening balance
    await ledgerRepo.setProjectOpeningBalance(
      projectId: project.id,
      amount: 0,
    );
    expect(await ledgerRepo.getProjectOpeningBalance(project.id), isNull);
    snap = await ledgerRepo.projectSnapshot(project.id);
    expect(snap.spent, equals(0));
    expect(snap.received, equals(0));
  });

  test('Bank opening balance get and set operations', () async {
    final bank = await entityRepo.createBank(name: 'Meezan Bank');
    final acct = Account(bank.id, bank.name, AccountType.asset);

    await ledgerRepo.postOpeningBalance(
      bankAccount: acct,
      amount: 100000,
    );
    expect(await ledgerRepo.getBankOpeningBalance(bank.id), equals(100000));

    // Edit bank opening balance
    await ledgerRepo.setBankOpeningBalance(
      bankAccount: acct,
      amount: 150000,
    );
    expect(await ledgerRepo.getBankOpeningBalance(bank.id), equals(150000));

    // Clear bank opening balance
    await ledgerRepo.setBankOpeningBalance(
      bankAccount: acct,
      amount: 0,
    );
    expect(await ledgerRepo.getBankOpeningBalance(bank.id), isNull);
  });
}
