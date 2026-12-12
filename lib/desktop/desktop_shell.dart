import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/auth/login_screen.dart';
import 'package:bismillah_constructions/desktop/tabs/dashboard_tab.dart';
import 'package:bismillah_constructions/desktop/tabs/manage_tab.dart';
import 'package:bismillah_constructions/desktop/tabs/reports_tab.dart';
import 'package:bismillah_constructions/desktop/tabs/settings_tab.dart';
import 'package:bismillah_constructions/desktop/tabs/transactions_tab.dart';
import 'package:bismillah_constructions/desktop/widgets/window_bar.dart';

class _TabDef {
  const _TabDef(this.label, this.icon, this.selectedIcon, this.builder);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget Function() builder;
}

/// The desktop application shell: a retractable
/// left [NavigationRail] with the same five destinations as the phone's
/// bottom bar (Dashboard, Transactions, Manage, Reports [admin], Settings),
/// and an [IndexedStack] of per-tab [Navigator]s so each tab keeps its own
/// back-stack and state. The window bar above it (menu toggle, tab title,
/// account, window buttons) is [WindowBar], mounted by `DesktopApp`.
class DesktopShell extends ConsumerStatefulWidget {
  const DesktopShell({super.key});

  @override
  ConsumerState<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends ConsumerState<DesktopShell> {
  int _index = 0;

  final Map<String, GlobalKey<NavigatorState>> _navKeysByLabel = {};

  List<_TabDef> _visibleTabs(bool isAdmin) {
    return [
      _TabDef('Dashboard', Icons.dashboard_outlined, Icons.dashboard,
          () => const DashboardTab()),
      _TabDef('Transactions', Icons.receipt_long_outlined, Icons.receipt_long,
          () => const TransactionsTab()),
      _TabDef('Manage', Icons.tune_outlined, Icons.tune,
          () => const ManageTab()),
      if (isAdmin)
        _TabDef('Reports', Icons.assessment_outlined, Icons.assessment,
            () => const ReportsTab()),
      _TabDef('Settings', Icons.settings_outlined, Icons.settings,
          () => const SettingsTab()),
    ];
  }

  GlobalKey<NavigatorState> _getNavKey(String label) {
    return _navKeysByLabel.putIfAbsent(label, () => GlobalKey<NavigatorState>());
  }

  void _select(int i, List<_TabDef> tabs) {
    if (i == _index) {
      // Re-tapping the active tab pops it back to its root screen.
      _getNavKey(tabs[i].label).currentState?.popUntil((r) => r.isFirst);
    } else {
      setState(() => _index = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    if (user == null) {
      return const LoginScreen();
    }
    final isAdmin = user.isAdmin;
    final tabs = _visibleTabs(isAdmin);
    if (_index >= tabs.length) {
      _index = 0;
    }

    final scheme = Theme.of(context).colorScheme;
    final railExtended = ref.watch(desktopRailExtendedProvider);

    // Publish the current tab's label for the window bar.
    final title = tabs[_index].label;
    if (ref.read(desktopTabTitleProvider) != title) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.read(desktopTabTitleProvider.notifier).state = title;
      });
    }

    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                _buildRail(scheme, tabs, railExtended),
                VerticalDivider(width: 1, thickness: 1, color: scheme.outlineVariant),
                Expanded(
                  child: IndexedStack(
                    index: _index,
                    children: [
                      for (var i = 0; i < tabs.length; i++)
                        Navigator(
                          key: _getNavKey(tabs[i].label),
                          onGenerateRoute: (settings) => MaterialPageRoute(
                            builder: (_) => tabs[i].builder(),
                            settings: settings,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRail(
      ColorScheme scheme, List<_TabDef> tabs, bool railExtended) {
    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: MediaQuery.sizeOf(context).height - kWindowBarHeight,
        ),
        child: IntrinsicHeight(
          child: NavigationRail(
            extended: railExtended,
            minWidth: 64,
            minExtendedWidth: 208,
            selectedIndex: _index,
            onDestinationSelected: (i) => _select(i, tabs),
            labelType: railExtended ? null : NavigationRailLabelType.none,
            destinations: [
              for (final t in tabs)
                NavigationRailDestination(
                  icon: Icon(t.icon),
                  selectedIcon: Icon(t.selectedIcon),
                  label: Text(t.label),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
