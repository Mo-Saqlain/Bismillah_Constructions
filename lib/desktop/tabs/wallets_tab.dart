import 'package:flutter/material.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/mobile/features/parties/banks_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/bank_ledger_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// Banks and Wallets tab for desktop. Includes bank/wallet management,
/// inter-wallet transfer transactions, and bank statement ledger.
class WalletsTab extends StatelessWidget {
  const WalletsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return TabScreenHost(
      screens: [
        SubScreen(Icons.account_balance_outlined, 'Manage Banks & Wallets',
            (_) => const BanksScreen()),
        SubScreen(Icons.swap_horiz_outlined, 'Wallet Transfer',
            (reset) => TransactionFormScreen(
                kind: TxnKind.walletTransfer, onSaved: reset)),
        SubScreen(Icons.menu_book_outlined, 'Bank / Wallet Ledger',
            (_) => const BankLedgerPickerScreen()),
      ],
    );
  }
}
