import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/followups/followups_screen.dart';
import 'package:bismillah_constructions/mobile/features/manage/labour_types_screen.dart';
import 'package:bismillah_constructions/mobile/features/manage/material_types_screen.dart';
import 'package:bismillah_constructions/mobile/features/parties/banks_screen.dart';
import 'package:bismillah_constructions/mobile/features/parties/parties_screen.dart';
import 'package:bismillah_constructions/mobile/features/projects/projects_screen.dart';
import 'package:bismillah_constructions/desktop/screens/project_create_screen.dart';
import 'package:bismillah_constructions/desktop/tabs/users_tab.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// "Manage" rail destination — mirrors the mobile Manage tab: every
/// entity-management screen in one place. Users & Access is admin-only and
/// sits last so the other sub-tab indices don't shift with the role.
class ManageTab extends ConsumerWidget {
  const ManageTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(currentUserProvider)?.isAdmin == true;

    return TabScreenHost(
      screens: [
        SubScreen(Icons.apartment_outlined, 'Projects',
            (_) => const ProjectsScreen()),
        SubScreen(Icons.add_business_outlined, 'New Project',
            (reset) => ProjectCreateScreen(onSaved: reset)),
        SubScreen(Icons.local_shipping_outlined, 'Suppliers',
            (_) => const SuppliersScreen()),
        SubScreen(Icons.account_balance_outlined, 'Banks & Wallets',
            (_) => const BanksScreen()),
        SubScreen(Icons.category_outlined, 'Material Types',
            (_) => const MaterialTypesScreen()),
        SubScreen(Icons.engineering_outlined, 'Labour Types',
            (_) => const LabourTypesScreen()),
        SubScreen(Icons.pending_actions_outlined, 'Recovery Follow-ups',
            (_) => const FollowUpsScreen()),
        if (isAdmin)
          SubScreen(Icons.admin_panel_settings_outlined, 'Users & Access',
              (_) => const UsersTab()),
      ],
    );
  }
}
