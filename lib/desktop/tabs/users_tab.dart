import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/manage/user_management_screen.dart';
import 'package:bismillah_constructions/desktop/widgets/tab_screen_host.dart';

/// User administration, shown as Manage → Users & Access. Restricted to
/// administrators / superusers; the guard here is defence in depth on top of
/// Manage hiding the entry for regular users.
class UsersTab extends ConsumerWidget {
  const UsersTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (user?.isAdmin != true) {
      return const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Access Denied: User administration is restricted to administrator / superuser.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
          ),
        ),
      );
    }

    return TabScreenHost(
      secondary: true,
      screens: [
        SubScreen(
          Icons.vpn_key_outlined,
          'Access Requests',
          (_) => const UserManagementScreen(initialIndex: 0),
        ),
        SubScreen(
          Icons.manage_accounts_outlined,
          'App Users',
          (_) => const UserManagementScreen(initialIndex: 1),
        ),
      ],
    );
  }
}

