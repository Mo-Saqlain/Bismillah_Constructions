import 'package:flutter/material.dart';

import 'package:bismillah_constructions/mobile/features/home/home_screen.dart' show kPillNavReservedHeight;
import 'package:bismillah_constructions/mobile/features/transactions/transaction_history_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_picker_screen.dart';

/// "Transactions" tab — every way to record money moving, plus the
/// history of what has already been recorded.
class TransactionsScreen extends StatelessWidget {
  const TransactionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Transactions'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(
            12, 12, 12, 12 + kPillNavReservedHeight),
        children: [
          Card(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: scheme.primary.withValues(alpha: 0.15),
                child: Icon(Icons.receipt_long, color: scheme.primary),
              ),
              title: const Text('Transaction History',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const TransactionHistoryScreen()),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
            child: Text(
              'New Transaction',
              style: TextStyle(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontSize: 13,
                letterSpacing: 0.3,
              ),
            ),
          ),
          for (final kind in kPickerTxnKinds) ...[
            TransactionKindTile(kind: kind),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
