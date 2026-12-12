// Desktop custom window bar: merged title bar + app bar.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:bismillah_constructions/desktop/widgets/window_bar.dart';
import 'package:bismillah_constructions/shared/data/models/app_user.dart';
import 'package:bismillah_constructions/shared/providers/auth_provider.dart';

void main() {
  Future<void> pumpBar(WidgetTester tester, AppUser? user,
      {String? title}) async {
    tester.view.physicalSize = const Size(1280, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(ProviderScope(
      overrides: [
        currentUserProvider.overrideWithValue(user),
        if (title != null)
          desktopTabTitleProvider.overrideWith((ref) => title),
      ],
      child: MaterialApp(
        builder: (context, child) => WindowFrame(child: child),
        home: const Scaffold(body: Text('page body')),
      ),
    ));
    await tester.pump();
  }

  const admin = AppUser(
    id: 'a1',
    username: 'admin',
    passwordHash: 'hash',
    role: 'admin',
    createdAt: '2026-01-01',
    updatedAt: '2026-01-01',
  );

  testWidgets('signed in: one bar with menu, tab title and account avatar',
      (tester) async {
    await pumpBar(tester, admin, title: 'Settings');

    expect(find.text('page body'), findsOneWidget,
        reason: 'the page renders under the bar');
    expect(find.text('Bismillah'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsOneWidget);
    expect(find.text('A'), findsOneWidget, reason: 'avatar initial');
    // The old chip and standalone logout button are gone.
    expect(find.text('admin (ADMIN)'), findsNothing);
    expect(find.byIcon(Icons.logout), findsNothing);

    await tester.tap(find.text('A'));
    await tester.pumpAndSettle();
    expect(find.text('Log out'), findsOneWidget);
    expect(find.text('Admin'), findsOneWidget);
  });

  testWidgets('menu button toggles the rail state', (tester) async {
    await pumpBar(tester, admin, title: 'Dashboard');
    final container = ProviderScope.containerOf(
        tester.element(find.text('page body')));
    expect(container.read(desktopRailExtendedProvider), isTrue);

    await tester.tap(find.byIcon(Icons.menu));
    await tester.pump();
    expect(container.read(desktopRailExtendedProvider), isFalse);
  });

  testWidgets('signed out (login): bar shows no account or menu',
      (tester) async {
    await pumpBar(tester, null);
    expect(find.text('Bismillah'), findsOneWidget);
    expect(find.byIcon(Icons.menu), findsNothing);
    expect(find.byType(CircleAvatar), findsNothing);
  });
}
