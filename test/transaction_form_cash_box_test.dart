// Mobile Material Buy / Labour forms: the Cash box starts unticked (on
// credit) and the wallet picker only appears once it is ticked.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_picker_screen.dart';
import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/data/models/labour_type_def.dart';
import 'package:bismillah_constructions/shared/data/models/material_type_def.dart';
import 'package:bismillah_constructions/shared/data/models/party.dart';
import 'package:bismillah_constructions/shared/data/models/project.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';

void main() {
  final now = DateTime(2026, 12, 1);

  Future<void> pumpForm(WidgetTester tester, TxnKind kind) async {
    tester.view.physicalSize = const Size(500, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        activeProjectsProvider.overrideWith((ref) async =>
            [Project(id: 'p1', name: 'Gulberg House', createdAt: now)]),
        suppliersProvider.overrideWith((ref) async =>
            [Party(id: 's1', name: 'Ali Traders', createdAt: now)]),
        cashLikeAccountsProvider
            .overrideWith((ref) async => Accounts.systemCashLike),
        materialTypesProvider.overrideWith((ref) async => [
              MaterialTypeDef(
                  id: 'm1',
                  name: 'Cement',
                  isBuiltin: true,
                  sortOrder: 0,
                  createdAt: now,
                  uom: 'bag'),
            ]),
        labourTypesProvider
            .overrideWith((ref) async => const <LabourTypeDef>[]),
      ],
      child: MaterialApp(home: TransactionFormScreen(kind: kind)),
    ));
    await tester.pumpAndSettle();
  }

  Finder walletPicker() => find.byType(DropdownMenu<Account>);
  Finder cashBox() => find.widgetWithText(CheckboxListTile, 'Cash');

  testWidgets('Material Buy: on credit by default, Cash reveals the wallet',
      (tester) async {
    await pumpForm(tester, TxnKind.materialBuy);
    expect(tester.widget<CheckboxListTile>(cashBox()).value, isFalse);
    expect(walletPicker(), findsNothing);
    expect(find.text('On credit — owed to the supplier'), findsOneWidget);
    expect(find.text('Material Supplier *'), findsOneWidget);

    await tester.tap(cashBox());
    await tester.pumpAndSettle();

    expect(walletPicker(), findsOneWidget);
    expect(find.text('Material Supplier *'), findsNothing,
        reason: 'counter purchases have no supplier');
  });

  testWidgets('Labour: one form, credit by default, Cash makes it a payment',
      (tester) async {
    await pumpForm(tester, TxnKind.labourCredit);
    expect(find.text('Labour'), findsWidgets);
    expect(tester.widget<CheckboxListTile>(cashBox()).value, isFalse);
    expect(walletPicker(), findsNothing);
    expect(find.text('     Cr  ${Accounts.supplierPayables.name}'),
        findsOneWidget,
        reason: 'unticked posts Labour on Credit');

    await tester.tap(cashBox());
    await tester.pumpAndSettle();

    expect(walletPicker(), findsOneWidget);
    expect(find.text('     Cr  Cash / Bank'), findsOneWidget,
        reason: 'ticked posts a Labour Payment from the wallet');
  });

  test('picker offers a single Labour entry', () {
    expect(kPickerTxnKinds.contains(TxnKind.labourPayment), isFalse);
    expect(kPickerTxnKinds.contains(TxnKind.labourCredit), isTrue);
  });
}
