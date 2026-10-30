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

/// Consolidated Reports tab. Brings together every ledger, financial
/// statement, aging report, and project analysis in one place — no more
/// hunting through entity tabs. Visible to admin / super_user only
/// (gated in DesktopShell and guarded internally).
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

    return TabScreenHost(
      screens: [
        // ── Ledgers ───────────────────────────────────────────────────
        SubScreen(Icons.menu_book_outlined, 'Project Ledger',
            (_) => const ProjectLedgerPickerScreen()),
        SubScreen(Icons.menu_book_outlined, 'Supplier Ledger',
            (_) => const SupplierLedgerPickerScreen()),
        SubScreen(Icons.menu_book_outlined, 'Wage Ledger',
            (_) => const WageLedgerPickerScreen()),
        SubScreen(Icons.menu_book_outlined, 'Bank / Wallet Ledger',
            (_) => const BankLedgerPickerScreen()),

        // ── Financial Statements ──────────────────────────────────────
        SubScreen(Icons.receipt_long_outlined, 'Income Statement',
            (_) => const IncomeStatementScreen()),
        SubScreen(Icons.balance_outlined, 'Balance Sheet',
            (_) => const BalanceSheetScreen()),
        SubScreen(Icons.waterfall_chart_outlined, 'Cash Flow',
            (_) => const CashFlowScreen()),
        SubScreen(Icons.timeline_outlined, 'Monthly P&L Trend',
            (_) => const IncomeTrendScreen()),
        SubScreen(Icons.balance, 'Trial Balance',
            (_) => const TrialBalanceScreen()),

        // ── Aging & Balances ──────────────────────────────────────────
        SubScreen(Icons.account_balance_wallet_outlined, 'Payables & Receivables',
            (_) => const PayablesReceivablesScreen()),
        SubScreen(Icons.hourglass_bottom_outlined, 'Payables Aging',
            (_) => const AgingAnalysisScreen()),
        SubScreen(Icons.request_quote_outlined, 'Receivables Aging',
            (_) => const AgingReceivablesScreen()),

        // ── Operations & Project Analysis ─────────────────────────────
        SubScreen(Icons.bar_chart_outlined, 'Supplier Spending',
            (_) => const SupplierSpendingScreen()),
        SubScreen(Icons.donut_large_outlined, 'Budget vs Actual',
            (_) => const ProjectBvaPickerScreen()),
        SubScreen(Icons.leaderboard_outlined, 'Profitability',
            (_) => const ProjectProfitabilityScreen()),
        SubScreen(Icons.show_chart_outlined, 'Material Price Trend',
            (_) => const MaterialPriceTrendScreen()),
        SubScreen(Icons.price_change_outlined, 'Material Escalation',
            (_) => const MaterialEscalationScreen()),
      ],
    );
  }
}
