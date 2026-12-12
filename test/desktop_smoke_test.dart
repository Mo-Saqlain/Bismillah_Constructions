// Opens every desktop rail tab and every sub-tab under the real desktop
// theme and window frame, against a real (in-memory) database, and fails on
// any framework exception. Catches layout crashes that only appear with the
// desktop theme (e.g. an infinite-width button minimum inside a Row).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:bismillah_constructions/desktop/desktop_shell.dart';
import 'package:bismillah_constructions/desktop/desktop_theme.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';
import 'package:bismillah_constructions/desktop/widgets/window_bar.dart';
import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/db/local_db.dart';
import 'package:bismillah_constructions/shared/data/models/app_user.dart';
import 'package:bismillah_constructions/shared/data/repositories/entity_repository.dart';
import 'package:bismillah_constructions/shared/data/repositories/ledger_repository.dart';
import 'package:bismillah_constructions/shared/data/sync/sync_service.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  const admin = AppUser(
    id: 'a1',
    username: 'admin',
    passwordHash: 'hash',
    role: 'super_admin',
    createdAt: '2026-01-01',
    updatedAt: '2026-01-01',
  );

  for (final brightness in Brightness.values) {
    testWidgets('every desktop tab and sub-tab renders (${brightness.name})',
        (tester) async {
      tester.view.physicalSize = const Size(1366, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      // sqflite_ffi answers on a real isolate: let real time pass, then
      // flush the fake-async work those answers scheduled.
      Future<void> settle([int rounds = 8]) async {
        for (var i = 0; i < rounds; i++) {
          await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 15)));
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      late Database db;
      late LedgerRepository ledger;
      late EntityRepository entities;
      await tester.runAsync(() async {
        db = await openDatabase(
          inMemoryDatabasePath,
          version: 23,
          onCreate: (d, v) async => LocalDb.instance.applySchemaForTests(d),
        );
        await db.insert('app_settings',
            {'key': 'device_id', 'value': 'test-device'},
            conflictAlgorithm: ConflictAlgorithm.replace);
        ledger = LedgerRepository(db);
        entities = EntityRepository(db);
        // A little data so lists, ledgers and reports have rows to lay out.
        final p = await entities.createProject(name: 'Gulberg House',
            budget: 1000000);
        final s = await entities.createSupplier(
            name: 'Ali Traders', category: SupplierCategory.both);
        await entities.addMaterialType('Cement Bags', uom: 'bag');
        await ledger.postReceiveFromProject(
            amount: 500000, projectId: p.id, receivedInto: Accounts.cash);
        await ledger.postMaterialBuy(
            amount: 120000, projectId: p.id, supplierId: s.id);
        await ledger.postLabourCredit(
            amount: 3000, projectId: p.id, supplierId: s.id);
      });
      addTearDown(() => tester.runAsync(db.close));

      final errors = <String>[];
      final oldOnError = FlutterError.onError;
      FlutterError.onError = (d) => errors.add(d.exceptionAsString());
      addTearDown(() => FlutterError.onError = oldOnError);

      await tester.pumpWidget(ProviderScope(
        overrides: [
          dbProvider.overrideWith((ref) async => db),
          currentUserProvider.overrideWithValue(admin),
          syncServiceFutureProvider
              .overrideWith((ref) async => SyncService(ledger, entities)),
        ],
        child: MaterialApp(
          theme: buildDesktopTheme(brightness: brightness),
          builder: (context, child) => WindowFrame(child: child),
          home: const DesktopShell(),
        ),
      ));
      await settle();

      final visited = <String>[];

      Future<void> visitHosts(String path, Set<TabScreenHost> seen) async {
        final hosts = find
            .byType(TabScreenHost)
            .hitTestable()
            .evaluate()
            .map((e) => e.widget as TabScreenHost)
            .where((h) => !seen.contains(h))
            .toList();
        if (hosts.isEmpty) return;
        final host = hosts.first;
        seen.add(host);
        for (final sub in host.screens) {
          final label = find.descendant(
              of: find.byWidget(host), matching: find.text(sub.label));
          if (label.evaluate().isEmpty) continue;
          await tester.tap(label.first, warnIfMissed: false);
          await settle();
          visited.add('$path › ${sub.label}');
          expect(errors, isEmpty, reason: 'while opening $path › ${sub.label}');
          await visitHosts('$path › ${sub.label}', seen);
        }
      }

      final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
      for (final dest in rail.destinations) {
        final name = (dest.label as Text).data!;
        await tester.tap(find.descendant(
            of: find.byType(NavigationRail), matching: find.text(name)));
        await settle();
        visited.add(name);
        expect(errors, isEmpty, reason: 'while opening $name');
        await visitHosts(name, {});
      }

      expect(visited.length, greaterThan(15),
          reason: 'should have walked the sub-tabs: $visited');
      // Leave the tree before the DB closes.
      await tester.pumpWidget(const SizedBox.shrink());
      await settle(2);
    });
  }
}
