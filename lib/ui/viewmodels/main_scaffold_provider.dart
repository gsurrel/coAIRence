import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The app's top-level destinations.
enum AppTab {
  home(icon: Icons.home_outlined, activeIcon: Icons.home, label: 'Home'),
  profile(
    icon: Icons.person_outline,
    activeIcon: Icons.person,
    label: 'Profile',
  ),
  settings(
    icon: Icons.settings_outlined,
    activeIcon: Icons.settings,
    label: 'Settings',
  );

  const AppTab({
    required this.icon,
    required this.activeIcon,
    required this.label,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
}

final mainScaffoldTabProvider =
    NotifierProvider<MainScaffoldTabNotifier, AppTab>(
      MainScaffoldTabNotifier.new,
    );

class MainScaffoldTabNotifier extends Notifier<AppTab> {
  @override
  AppTab build() => AppTab.home;

  set tab(AppTab tab) => state = tab;
  AppTab get tab => state;
}
