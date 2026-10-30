import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/manage/user_management_screen.dart';
import 'package:bismillah_constructions/mobile/features/projects/projects_screen.dart';
import 'package:bismillah_constructions/mobile/features/parties/parties_screen.dart';
import 'package:bismillah_constructions/mobile/features/parties/banks_screen.dart';
import 'package:bismillah_constructions/mobile/features/manage/material_types_screen.dart';
import 'package:bismillah_constructions/mobile/features/manage/labour_types_screen.dart';
import 'package:bismillah_constructions/mobile/features/followups/followups_screen.dart';
import 'package:bismillah_constructions/mobile/features/transactions/transaction_form_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// Unified "Manage" tab for the desktop shell. Groups entity management,
/// transaction entry forms, and admin screens into a single sub-tab strip,
/// replacing the old entity-centric top-level rail tabs (Projects, Suppliers,
/// Materials, Labour, Wallets).
class ManageTab extends ConsumerWidget {
  const ManageTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final isAdmin = user == null || user.isAdmin;

    return TabScreenHost(
      screens: [
        // ── Transactions ──────────────────────────────────────────────
        SubScreen(Icons.south_west, 'Receive from Project',
            (reset) => TransactionFormScreen(
                kind: TxnKind.receiveFromProject, onSaved: reset)),
        SubScreen(Icons.shopping_cart_outlined, 'Material Buy (Credit)',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.materialBuy, onSaved: reset)),
        SubScreen(Icons.point_of_sale_outlined, 'Material Buy (Counter)',
            (reset) => TransactionFormScreen(
                kind: TxnKind.materialCounter, onSaved: reset)),
        SubScreen(Icons.payments_outlined, 'Labour Payment',
            (reset) => TransactionFormScreen(
                kind: TxnKind.labourPayment, onSaved: reset)),
        SubScreen(Icons.schedule_outlined, 'Labour on Credit',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.labourCredit, onSaved: reset)),
        SubScreen(Icons.payments_outlined, 'Supplier Payment',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.supplierPay, onSaved: reset)),
        SubScreen(Icons.swap_horiz_outlined, 'Wallet Transfer',
            (reset) => TransactionFormScreen(
                kind: TxnKind.walletTransfer, onSaved: reset)),
        SubScreen(Icons.logout_outlined, 'Personal / Owner Draw',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.personalDraw, onSaved: reset)),
        SubScreen(Icons.percent_outlined, 'Service Fee',
            (reset) =>
                TransactionFormScreen(kind: TxnKind.serviceFee, onSaved: reset)),

        // ── Entity management ─────────────────────────────────────────
        SubScreen(Icons.apartment_outlined, 'Projects',
            (_) => const ProjectsScreen()),
        SubScreen(Icons.handshake_outlined, 'Suppliers',
            (_) => const SuppliersScreen()),
        SubScreen(Icons.account_balance_outlined, 'Wallets & Banks',
            (_) => const BanksScreen()),
        SubScreen(Icons.category_outlined, 'Material Types',
            (_) => const MaterialTypesScreen()),
        SubScreen(Icons.badge_outlined, 'Labour Types',
            (_) => const LabourTypesScreen()),
        SubScreen(Icons.pending_actions_outlined, 'Follow-ups',
            (_) => const FollowUpsScreen()),

        // ── Admin only ────────────────────────────────────────────────
        if (isAdmin)
          SubScreen(Icons.admin_panel_settings_outlined, 'User Management',
              (_) => const UserManagementScreen()),
      ],
    );
  }
}
