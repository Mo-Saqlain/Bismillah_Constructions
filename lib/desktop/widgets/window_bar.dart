import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:window_manager/window_manager.dart';

import 'package:bismillah_constructions/shared/core/error_reporter.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/shared/widgets/sync_indicator.dart';

/// Whether the shell's navigation rail is extended. Lives here (not in the
/// shell) because the toggle button is in the window bar.
final desktopRailExtendedProvider = StateProvider<bool>((_) => true);

/// Label of the shell's current tab, shown in the window bar.
final desktopTabTitleProvider = StateProvider<String?>((_) => null);

/// Height of the combined title bar + app bar.
const double kWindowBarHeight = 44;

/// True when running as a real desktop window (not in tests / web), i.e.
/// when window_manager calls will actually reach the native side.
bool get _hasWindow =>
    !kIsWeb &&
    (Platform.isWindows || Platform.isLinux || Platform.isMacOS) &&
    !Platform.environment.containsKey('FLUTTER_TEST');

/// Puts the custom [WindowBar] above every screen (login included). Used as
/// `MaterialApp.builder`, so it sits above the app's Navigator; it supplies
/// its own [Overlay] so tooltips and the account menu in the bar work.
class WindowFrame extends StatelessWidget {
  const WindowFrame({super.key, required this.child});
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Overlay(
      initialEntries: [
        OverlayEntry(
          builder: (_) => Column(
            children: [
              const WindowBar(),
              Expanded(child: child ?? const SizedBox.shrink()),
            ],
          ),
        ),
      ],
    );
  }
}

/// One bar replacing both the Windows title bar (hidden via window_manager
/// in `main_desktop.dart`) and the old in-app top bar:
///
///   [menu] Bismillah | Tab   …drag to move…   [sync][theme][account] [– □ ×]
///
/// The empty middle drags the window; double-clicking it maximizes.
class WindowBar extends ConsumerWidget {
  const WindowBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final user = ref.watch(currentUserProvider);
    final title = ref.watch(desktopTabTitleProvider);
    final railExtended = ref.watch(desktopRailExtendedProvider);

    final mode = ref.watch(themeModeProvider);
    final isDark = mode == ThemeMode.dark ||
        (mode == ThemeMode.system &&
            MediaQuery.platformBrightnessOf(context) == Brightness.dark);

    // One look for every action button in the bar (SyncIndicator included):
    // square, compact, muted until hovered.
    final actionStyle = IconButton.styleFrom(
      fixedSize: const Size(36, 36),
      minimumSize: const Size(36, 36),
      padding: EdgeInsets.zero,
      iconSize: 19,
      foregroundColor: scheme.onSurfaceVariant,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
    );

    Widget dragArea(Widget child) =>
        _hasWindow ? DragToMoveArea(child: child) : child;

    return Material(
      color: theme.cardColor,
      child: Container(
        height: kWindowBarHeight,
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
        ),
        child: IconButtonTheme(
          data: IconButtonThemeData(style: actionStyle),
          child: Row(
            children: [
              const SizedBox(width: 6),
              if (user != null)
                IconButton(
                  tooltip: railExtended ? 'Collapse menu' : 'Expand menu',
                  icon: const Icon(Icons.menu),
                  onPressed: () => ref
                      .read(desktopRailExtendedProvider.notifier)
                      .update((v) => !v),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(Icons.foundation, size: 18, color: scheme.primary),
                ),
              Expanded(
                child: dragArea(
                  SizedBox.expand(
                    child: Row(
                      children: [
                        const SizedBox(width: 6),
                        Text('Bismillah',
                            style: TextStyle(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              letterSpacing: 0.2,
                            )),
                        if (user != null && title != null) ...[
                          const SizedBox(width: 10),
                          Container(
                              width: 1,
                              height: 18,
                              color: scheme.outlineVariant),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              title,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (user != null) const SyncIndicator(),
              IconButton(
                tooltip: isDark ? 'Light mode' : 'Dark mode',
                icon: Icon(isDark
                    ? Icons.light_mode_outlined
                    : Icons.dark_mode_outlined),
                onPressed: () => ref
                    .read(themeModeProvider.notifier)
                    .setMode(isDark ? ThemeMode.light : ThemeMode.dark),
              ),
              if (user != null) ...[
                const SizedBox(width: 4),
                _AccountButton(
                  name: user.username,
                  role: user.role,
                  isAdmin: user.isAdmin,
                ),
              ],
              const SizedBox(width: 8),
              if (_hasWindow) const _WindowButtons(),
            ],
          ),
        ),
      ),
    );
  }
}

/// Round avatar with the user's initial; opens a small menu with who is
/// signed in and Log out.
class _AccountButton extends ConsumerWidget {
  const _AccountButton({
    required this.name,
    required this.role,
    required this.isAdmin,
  });

  final String name;
  final String role;
  final bool isAdmin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();

    return MenuAnchor(
      alignmentOffset: const Offset(-150, 4),
      menuChildren: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 2),
              Row(
                children: [
                  Icon(
                    isAdmin ? Icons.admin_panel_settings : Icons.person,
                    size: 14,
                    color: scheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(_roleLabel(role),
                      style: TextStyle(
                          fontSize: 12, color: scheme.onSurfaceVariant)),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        MenuItemButton(
          leadingIcon: Icon(Icons.logout, size: 18, color: scheme.error),
          onPressed: () async {
            await ref.read(authNotifierProvider.notifier).logout();
            ErrorReporter.messengerKey.currentState?.showSnackBar(
              const SnackBar(
                content: Text('Logged out.'),
                duration: Duration(seconds: 3),
              ),
            );
          },
          child: Text('Log out', style: TextStyle(color: scheme.error)),
        ),
      ],
      builder: (context, controller, _) => Tooltip(
        message: '$name · ${_roleLabel(role)}',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () =>
              controller.isOpen ? controller.close() : controller.open(),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: CircleAvatar(
              radius: 14,
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              child: Text(initial,
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }

  static String _roleLabel(String role) => switch (role) {
        'super_admin' => 'Super admin',
        'admin' => 'Admin',
        _ => 'User',
      };
}

/// Minimize / maximize-restore / close, sized and coloured like the native
/// Windows caption buttons (close turns red on hover).
class _WindowButtons extends StatefulWidget {
  const _WindowButtons();

  @override
  State<_WindowButtons> createState() => _WindowButtonsState();
}

class _WindowButtonsState extends State<_WindowButtons> with WindowListener {
  bool _maximized = false;

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
    windowManager.isMaximized().then((v) {
      if (mounted) setState(() => _maximized = v);
    });
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    super.dispose();
  }

  @override
  void onWindowMaximize() => setState(() => _maximized = true);

  @override
  void onWindowUnmaximize() => setState(() => _maximized = false);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _CaptionButton(
          tooltip: 'Minimize',
          icon: Icons.remove,
          onPressed: windowManager.minimize,
        ),
        _CaptionButton(
          tooltip: _maximized ? 'Restore' : 'Maximize',
          icon: _maximized ? Icons.filter_none : Icons.crop_square,
          iconSize: _maximized ? 14 : 16,
          onPressed: () => _maximized
              ? windowManager.unmaximize()
              : windowManager.maximize(),
        ),
        _CaptionButton(
          tooltip: 'Close',
          icon: Icons.close,
          isClose: true,
          onPressed: windowManager.close,
        ),
      ],
    );
  }
}

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.iconSize = 16,
    this.isClose = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final double iconSize;
  final bool isClose;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = !_hover
        ? Colors.transparent
        : widget.isClose
            ? const Color(0xFFE81123)
            : scheme.onSurface.withValues(alpha: 0.08);
    final fg = _hover && widget.isClose ? Colors.white : scheme.onSurface;

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: Container(
            width: 46,
            height: kWindowBarHeight,
            color: bg,
            child: Icon(widget.icon, size: widget.iconSize, color: fg),
          ),
        ),
      ),
    );
  }
}
