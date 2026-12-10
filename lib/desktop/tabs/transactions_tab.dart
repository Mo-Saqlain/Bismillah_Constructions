import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_history_screen.dart';
import 'package:bismillah_constructions/desktop/screens/expense_sheet_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// "Transactions" rail destination — mirrors the mobile Transactions tab:
/// the history of recorded transactions plus every transaction form.
/// Personal / Owner Draw stays admin-only on desktop and sits last so the
/// other sub-tab indices don't shift with the role.
class TransactionsTab extends ConsumerWidget {
  const TransactionsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(currentUserProvider)?.isAdmin == true;

    SubScreen form(IconData icon, TxnKind kind, [String? label]) => SubScreen(
          icon,
          label ?? kind.label,
          (reset) => TransactionFormScreen(kind: kind, onSaved: reset),
        );

    return TabScreenHost(
      screens: [
        SubScreen(Icons.receipt_long_outlined, 'History',
            (_) => const TransactionHistoryScreen()),
        // Multi-row sheets replace the single Material Buy / Labour Payment /
        // Labour on Credit forms on desktop: the checkbox per row picks
        // counter-vs-credit (material) or paid-vs-credit (labour). Editing
        // an existing entry from History still opens the single form.
        SubScreen(Icons.shopping_cart_outlined, 'Material Buy',
            (_) => const ExpenseSheetScreen(kind: ExpenseSheetKind.material)),
        SubScreen(Icons.engineering_outlined, 'Labour',
            (_) => const ExpenseSheetScreen(kind: ExpenseSheetKind.labour)),
        form(Icons.local_shipping_outlined, TxnKind.supplierPay),
        form(Icons.south_west, TxnKind.receiveFromProject),
        form(Icons.percent_outlined, TxnKind.serviceFee),
        form(Icons.swap_horiz_outlined, TxnKind.walletTransfer),
        if (isAdmin)
          form(Icons.logout_outlined, TxnKind.personalDraw,
              'Personal / Owner Draw'),
      ],
    );
  }
}
