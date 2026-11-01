import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/followups/followups_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/aging_analysis_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/aging_receivables_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/balance_sheet_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/cash_flow_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/income_statement_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/income_trend_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/payables_receivables_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// Financial statements and cross-cutting reports tab. Visible to
/// administrator / superuser only.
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
        // ── Financial Statements ──────────────────────────────────────
        SubScreen(Icons.receipt_long_outlined, 'Income Statement',
            (_) => const IncomeStatementScreen()),
        SubScreen(Icons.balance_outlined, 'Balance Sheet',
            (_) => const BalanceSheetScreen()),
        SubScreen(Icons.show_chart, 'Cash Flow Statement',
            (_) => const CashFlowScreen()),
        SubScreen(Icons.trending_up, 'Monthly P&L Trend',
            (_) => const IncomeTrendScreen()),

        // ── Balances & Aging ──────────────────────────────────────────
        SubScreen(Icons.account_balance_wallet_outlined, 'Payables & Receivables',
            (_) => const PayablesReceivablesScreen()),
        SubScreen(Icons.hourglass_bottom_outlined, 'Payables Aging',
            (_) => const AgingAnalysisScreen()),
        SubScreen(Icons.request_quote_outlined, 'Receivables Aging',
            (_) => const AgingReceivablesScreen()),
        SubScreen(Icons.pending_actions_outlined, 'Recovery Follow-ups',
            (_) => const FollowUpsScreen()),
      ],
    );
  }
}
