import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/mobile/features/home/home_screen.dart';
import 'package:bismillah_constructions/mobile/features/reports/reports_screen.dart';
import 'package:bismillah_constructions/desktop/desktop_shell.dart';
import 'package:bismillah_constructions/desktop/tabs/reports_tab.dart';
import 'package:bismillah_constructions/desktop/tabs/users_tab.dart';
import 'package:bismillah_constructions/shared/data/models/app_user.dart';
import 'package:bismillah_constructions/shared/providers/auth_provider.dart';

void main() {
  testWidgets('Regular user cannot see Reports tab on mobile HomeScreen', (tester) async {
    const regularUser = AppUser(
      id: 'user_1',
      username: 'worker1',
      passwordHash: 'hash',
      role: 'user',
      createdAt: '2026-01-01',
      updatedAt: '2026-01-01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(regularUser),
        ],
        child: const MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.bySemanticsLabel('Dashboard'), findsOneWidget);
    expect(find.bySemanticsLabel('Transactions'), findsOneWidget);
    expect(find.bySemanticsLabel('Manage'), findsOneWidget);
    expect(find.bySemanticsLabel('Settings'), findsOneWidget);
    expect(find.bySemanticsLabel('Reports'), findsNothing);
    expect(find.byIcon(Icons.assessment_outlined), findsNothing);
    expect(find.byIcon(Icons.assessment), findsNothing);
  });

  testWidgets('Admin user can see Reports tab on mobile HomeScreen', (tester) async {
    const adminUser = AppUser(
      id: 'admin_1',
      username: 'admin',
      passwordHash: 'hash',
      role: 'admin',
      createdAt: '2026-01-01',
      updatedAt: '2026-01-01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(adminUser),
        ],
        child: const MaterialApp(
          home: HomeScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.bySemanticsLabel('Reports'), findsOneWidget);
    expect(find.byIcon(Icons.assessment_outlined), findsOneWidget);
  });

  testWidgets('Regular user navigating to ReportsScreen sees Access Denied', (tester) async {
    const regularUser = AppUser(
      id: 'user_2',
      username: 'worker2',
      passwordHash: 'hash',
      role: 'user',
      createdAt: '2026-01-01',
      updatedAt: '2026-01-01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(regularUser),
        ],
        child: const MaterialApp(
          home: ReportsScreen(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Access Denied: Reports are restricted'), findsOneWidget);
  });

  testWidgets('Regular user cannot see Reports in DesktopShell navigation rail', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const regularUser = AppUser(
      id: 'user_3',
      username: 'worker3',
      passwordHash: 'hash',
      role: 'user',
      createdAt: '2026-01-01',
      updatedAt: '2026-01-01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(regularUser),
        ],
        child: const MaterialApp(
          home: DesktopShell(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Reports'), findsNothing);
    expect(find.byIcon(Icons.assessment_outlined), findsNothing);
    expect(find.text('Dashboard'), findsWidgets);
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(
      [for (final d in rail.destinations) (d.label as Text).data],
      ['Dashboard', 'Transactions', 'Manage', 'Settings'],
    );
  });

  testWidgets('Admin user can see Reports in DesktopShell navigation rail', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    const adminUser = AppUser(
      id: 'admin_2',
      username: 'admin2',
      passwordHash: 'hash',
      role: 'super_admin',
      createdAt: '2026-01-01',
      updatedAt: '2026-01-01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(adminUser),
        ],
        child: const MaterialApp(
          home: DesktopShell(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Reports'), findsWidgets);
    expect(find.byIcon(Icons.assessment_outlined), findsWidgets);
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(
      [for (final d in rail.destinations) (d.label as Text).data],
      ['Dashboard', 'Transactions', 'Manage', 'Reports', 'Settings'],
    );
  });

  testWidgets('Regular user directly viewing ReportsTab on Desktop sees Access Denied', (tester) async {
    const regularUser = AppUser(
      id: 'user_4',
      username: 'worker4',
      passwordHash: 'hash',
      role: 'user',
      createdAt: '2026-01-01',
      updatedAt: '2026-01-01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(regularUser),
        ],
        child: const MaterialApp(
          home: ReportsTab(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Access Denied: Reports are restricted'), findsOneWidget);
  });

  testWidgets('Regular user directly viewing UsersTab on Desktop sees Access Denied', (tester) async {
    const regularUser = AppUser(
      id: 'user_5',
      username: 'worker5',
      passwordHash: 'hash',
      role: 'user',
      createdAt: '2026-01-01',
      updatedAt: '2026-01-01',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          currentUserProvider.overrideWithValue(regularUser),
        ],
        child: const MaterialApp(
          home: UsersTab(),
        ),
      ),
    );

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('Access Denied: User administration is restricted'), findsOneWidget);
  });
}
