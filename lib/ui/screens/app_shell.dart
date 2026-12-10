import 'package:flutter/material.dart';

import '../../core/models.dart';
import '../../services/session_controller.dart';
import 'home_screen.dart';
import 'history_screen.dart';
import 'received_screen.dart';
import 'settings_screen.dart';

/// Mobile app shell: an extensible bottom navigation with four tabs
/// (home / received / history / more). Session flows (host, join,
/// transfer) are pushed on top as full-screen routes, so adding future
/// features is mostly a matter of adding another destination here.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final ctrl = SessionController.I;
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, _) {
        final received = ctrl.received.length;
        final unsent = ctrl.shareQueue.length;
        return Scaffold(
          body: IndexedStack(
            index: _tab,
            children: const [
              HomeScreen(embedded: true),
              ReceivedScreen(embedded: true),
              HistoryScreen(embedded: true),
              SettingsScreen(embedded: true),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'خانه',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: received > 0,
                  label: Text(received > 99 ? '+۹۹' : fa(received)),
                  child: const Icon(Icons.download_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: received > 0,
                  label: Text(received > 99 ? '+۹۹' : fa(received)),
                  child: const Icon(Icons.download_rounded),
                ),
                label: 'دریافتی‌ها',
              ),
              const NavigationDestination(
                icon: Icon(Icons.history_outlined),
                selectedIcon: Icon(Icons.history_rounded),
                label: 'تاریخچه',
              ),
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: unsent > 0,
                  label: Text(fa(unsent)),
                  child: const Icon(Icons.tune_outlined),
                ),
                selectedIcon: Badge(
                  isLabelVisible: unsent > 0,
                  label: Text(fa(unsent)),
                  child: const Icon(Icons.tune_rounded),
                ),
                label: 'بیشتر',
              ),
            ],
          ),
        );
      },
    );
  }
}
