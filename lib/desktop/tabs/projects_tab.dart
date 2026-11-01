import 'package:flutter/material.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/mobile/features/projects/projects_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/aging_receivables_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/project_bva_picker_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/project_ledger_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/project_profitability_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/trial_balance_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';
import 'package:bismillah_constructions/desktop/screens/project_create_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// Consolidated Projects tab for desktop. Includes project creation form,
/// full project directory, all project-related transactions (receive money,
/// service fee), and project-specific reports (ledger, BvA, profitability,
/// trial balance, aging receivables).
class ProjectsTab extends StatelessWidget {
  const ProjectsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return TabScreenHost(
      screens: [
        SubScreen(Icons.add_business_outlined, 'New Project',
            (reset) => ProjectCreateScreen(onSaved: reset)),
        SubScreen(Icons.apartment_outlined, 'All Projects',
            (_) => const ProjectsScreen()),
        SubScreen(Icons.south_west, 'Receive from Project',
            (reset) => TransactionFormScreen(
                kind: TxnKind.receiveFromProject, onSaved: reset)),
        SubScreen(Icons.percent_outlined, 'Service Fee',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.serviceFee, onSaved: reset)),
        SubScreen(Icons.menu_book_outlined, 'Project Ledger',
            (_) => const ProjectLedgerPickerScreen()),
        SubScreen(Icons.donut_large_outlined, 'Budget vs Actual',
            (_) => const ProjectBvaPickerScreen()),
        SubScreen(Icons.leaderboard_outlined, 'Project Profitability',
            (_) => const ProjectProfitabilityScreen()),
        SubScreen(Icons.balance, 'Project Trial Balance',
            (_) => const TrialBalanceScreen()),
        SubScreen(Icons.request_quote_outlined, 'Receivables & Payables',
            (_) => const AgingReceivablesScreen()),
      ],
    );
  }
}
