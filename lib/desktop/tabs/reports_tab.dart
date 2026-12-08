import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/reports/aging_analysis_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/aging_receivables_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/balance_sheet_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/bank_ledger_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/cash_flow_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/income_statement_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/income_trend_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/material_escalation_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/material_price_trend_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/payables_receivables_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/project_bva_picker_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/project_ledger_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/project_profitability_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/supplier_ledger_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/supplier_spending_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/trial_balance_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/wage_ledger_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// "Reports" rail destination — mirrors the mobile Reports tab, with each
/// of its sections as a group that opens its own secondary strip. Visible
/// to administrator / superuser only.
class ReportsTab extends ConsumerWidget {
  const ReportsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user?.isAdmin != true) {
      return const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Access Denied: Reports are restricted to administrator / superuser.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
          ),
        ),
      );
    }

    Widget group(List<SubScreen> screens) =>
        TabScreenHost(secondary: true, screens: screens);

    return TabScreenHost(
      screens: [
        SubScreen(Icons.menu_book_outlined, 'Ledgers', (_) => group([
              SubScreen(Icons.foundation_outlined, 'Project Ledger',
                  (_) => const ProjectLedgerPickerScreen()),
              SubScreen(Icons.local_shipping_outlined, 'Material Supplier Ledger',
                  (_) => const SupplierLedgerPickerScreen()),
              SubScreen(Icons.engineering_outlined, 'Labour Supplier Ledger',
                  (_) => const WageLedgerPickerScreen()),
              SubScreen(Icons.account_balance_outlined, 'Bank / Wallet Ledger',
                  (_) => const BankLedgerPickerScreen()),
            ])),
        SubScreen(Icons.receipt_long_outlined, 'Financial Statements',
            (_) => group([
                  SubScreen(Icons.receipt_long_outlined, 'Income Statement (P&L)',
                      (_) => const IncomeStatementScreen()),
                  SubScreen(Icons.balance_outlined, 'Balance Sheet',
                      (_) => const BalanceSheetScreen()),
                  SubScreen(Icons.show_chart, 'Cash Flow Statement',
                      (_) => const CashFlowScreen()),
                  SubScreen(Icons.trending_up, 'Monthly P&L Trend',
                      (_) => const IncomeTrendScreen()),
                ])),
        SubScreen(Icons.hourglass_bottom_outlined, 'Aging & Balances',
            (_) => group([
                  SubScreen(Icons.account_balance_wallet_outlined,
                      'Payables & Receivables Hub',
                      (_) => const PayablesReceivablesScreen()),
                  SubScreen(Icons.hourglass_bottom_outlined, 'Aging — Payables',
                      (_) => const AgingAnalysisScreen()),
                  SubScreen(Icons.request_quote_outlined, 'Aging — Receivables',
                      (_) => const AgingReceivablesScreen()),
                ])),
        SubScreen(Icons.leaderboard_outlined, 'Project Analysis',
            (_) => group([
                  SubScreen(Icons.bar_chart_outlined, 'Supplier-wise Spending',
                      (_) => const SupplierSpendingScreen()),
                  SubScreen(Icons.donut_large_outlined, 'Budget vs Actual',
                      (_) => const ProjectBvaPickerScreen()),
                  SubScreen(Icons.leaderboard_outlined, 'Project Profitability',
                      (_) => const ProjectProfitabilityScreen()),
                  SubScreen(Icons.show_chart_outlined, 'Material Price Trend',
                      (_) => const MaterialPriceTrendScreen()),
                  SubScreen(Icons.price_change_outlined,
                      'Material Price Escalation Claim',
                      (_) => const MaterialEscalationScreen()),
                  SubScreen(Icons.balance, 'Trial Balance',
                      (_) => const TrialBalanceScreen()),
                ])),
      ],
    );
  }
}
