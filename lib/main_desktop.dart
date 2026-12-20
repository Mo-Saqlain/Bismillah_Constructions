import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:window_manager/window_manager.dart';

import 'package:bismillah_constructions/shared/core/app_restart.dart';
import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/core/error_reporter.dart';
import 'package:bismillah_constructions/desktop/desktop_app.dart';

/// Desktop (Windows) entrypoint. Build/run with:
///   flutter run -d windows -t lib/main_desktop.dart
///
/// Cloud sync is enabled when the build supplies the Supabase dart-defines
/// (SUPABASE_URL / SUPABASE_ANON_KEY / SUPABASE_TENANT_ID — see
/// scripts/build_windows.ps1). Without them `SupabaseConfig.configured` is
/// false and the app runs local-only, exactly as before. The DB opens through
/// FFI automatically (see [LocalDb.open], which calls `sqfliteFfiInit` on
/// Windows/Linux).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Hide the native Windows title bar; the app draws its own (WindowBar),
  // merged with the app bar, with its own minimize / maximize / close.
  await windowManager.ensureInitialized();
  // The runner opens at 1360x820, larger than many laptop screens (1366x768,
  // or 1080p at 150% scaling), which pushes buttons off the edge. Fill the
  // screen there instead.
  final display = PlatformDispatcher.instance.displays.firstOrNull;
  final screen = display == null || display.devicePixelRatio <= 0
      ? const Size(1920, 1080)
      : display.size / display.devicePixelRatio;
  final tooSmall = screen.width < 1380 || screen.height < 880;
  await windowManager.waitUntilReadyToShow(
    WindowOptions(
      title: 'Bismillah Constructions',
      titleBarStyle: TitleBarStyle.hidden,
      minimumSize: Size(
        math.min(960, screen.width),
        math.min(600, screen.height),
      ),
    ),
    () async {
      if (tooSmall) await windowManager.maximize();
      await windowManager.show();
      await windowManager.focus();
    },
  );

  if (SupabaseConfig.configured) {
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
    );
  }

  // Route framework + async errors into the in-memory reporter (Settings →
  // Error Log surfaces them) and show a SnackBar so nothing fails silently.
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    ErrorReporter.report(
      details.exceptionAsString(),
      stack: details.stack,
      source: 'FlutterError',
    );
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    ErrorReporter.report(error, stack: stack, source: 'Async');
    return true;
  };
  ErrorWidget.builder = (details) {
    ErrorReporter.report(
      details.exceptionAsString(),
      stack: details.stack,
      source: 'ErrorWidget',
    );
    return _ErrorCard(message: details.exceptionAsString());
  };

  runApp(
    ValueListenableBuilder<int>(
      valueListenable: appRestartNotifier,
      builder: (context, count, child) => ProviderScope(
        key: ValueKey(count),
        child: const DesktopApp(),
      ),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.red.shade50,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, color: Colors.red, size: 48),
            const SizedBox(height: 12),
            const Text('Something went wrong',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.red)),
            const SizedBox(height: 8),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.red)),
          ],
        ),
      ),
    );
  }
}
