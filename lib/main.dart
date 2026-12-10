import 'dart:io';

import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'services/session_controller.dart';
import 'ui/screens/app_shell.dart';
import 'ui/screens/desktop_shell.dart';
import 'ui/screens/onboarding_screen.dart';
import 'ui/screens/share_screen.dart';
import 'ui/widgets/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // cryptography_flutter registers itself with the plugin system; the
  // platform-accelerated AES-GCM is picked up automatically on Android.
  await SessionController.I.bootstrap();
  runApp(const PeyvandApp());
}

class PeyvandApp extends StatelessWidget {
  const PeyvandApp({super.key});

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        return MaterialApp(
          title: 'پیوند — Peyvand',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(Brightness.light),
          darkTheme: buildAppTheme(Brightness.dark),
          themeMode: ctrl.themeMode,
          builder: (context, child) {
            return Directionality(textDirection: TextDirection.rtl, child: child!);
          },
          home: SnackBridge(
            child: _RootPicker(ctrl: ctrl),
          ),
        );
      },
    );
  }
}

class _RootPicker extends StatelessWidget {
  const _RootPicker({required this.ctrl});
  final SessionController ctrl;

  @override
  Widget build(BuildContext context) {
    if (Platform.isWindows) {
      return const DesktopShell();
    }
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        // First launch on Android: the guided permission flow before anything
        // else so the camera/storage/network prompts have context.
        if (Platform.isAndroid && !ctrl.onboarded) {
          return const OnboardingScreen();
        }
        // When Android hands files over via the system Share sheet, the
        // dedicated share landing screen becomes the entry point.
        if (ctrl.shareQueue.isNotEmpty) {
          return const ShareScreen();
        }
        return const AppShell();
      },
    );
  }
}
