import 'package:flutter/material.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/mobile/features/parties/parties_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/aging_analysis_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/supplier_ledger_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/supplier_spending_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/wage_ledger_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// Supplier & Labour settlement tab for desktop. Includes supplier directory,
/// payments (supplier + labour), ledgers (supplier + labour), payables aging,
/// and spending analysis.
class SuppliersTab extends StatelessWidget {
  const SuppliersTab({super.key});

  @override
  Widget build(BuildContext context) {
    return TabScreenHost(
      screens: [
        SubScreen(Icons.people_alt_outlined, 'Manage Suppliers',
            (_) => const SuppliersScreen()),
        SubScreen(Icons.payments_outlined, 'Supplier Payment',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.supplierPay, onSaved: reset)),
        SubScreen(Icons.payments_outlined, 'Labour Payment',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.labourPayment, onSaved: reset)),
        SubScreen(Icons.menu_book_outlined, 'Supplier Ledger',
            (_) => const SupplierLedgerPickerScreen()),
        SubScreen(Icons.engineering_outlined, 'Labour Ledger',
            (_) => const WageLedgerPickerScreen()),
        SubScreen(Icons.hourglass_bottom_outlined, 'Payables & Receivables',
            (_) => const AgingAnalysisScreen()),
        SubScreen(Icons.bar_chart_outlined, 'Supplier Spending',
            (_) => const SupplierSpendingScreen()),
      ],
    );
  }
}
