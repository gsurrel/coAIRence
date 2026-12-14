import 'package:coairence/ui/viewmodels/breath_page_provider.dart';
import 'package:coairence/ui/viewmodels/main_scaffold_provider.dart';
import 'package:coairence/ui/views/animated_backdrop.dart';
import 'package:coairence/ui/views/home_page.dart';
import 'package:coairence/ui/views/pattern_library_page.dart';
import 'package:coairence/ui/views/profile_page.dart';
import 'package:coairence/ui/views/settings_page.dart';
import 'package:coairence/ui/widgets/notched_nav_bar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// The app's tab shell.
class MainScaffold extends ConsumerStatefulWidget {
  const MainScaffold({super.key});

  @override
  ConsumerState<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends ConsumerState<MainScaffold>
    with TickerProviderStateMixin {
  AppTab _currentTab = AppTab.home;
  AppTab _previousTab = AppTab.home;

  late AnimationController _pageAnimationController;
  late Animation<double> _pageAnimation;

  @override
  void initState() {
    super.initState();
    final initialTab = ref.read(mainScaffoldTabProvider);
    _currentTab = initialTab;
    _previousTab = initialTab;
    _pageAnimationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );
    _pageAnimation = _animationBetween(_previousTab, _currentTab);
  }

  Animation<double> _animationBetween(AppTab from, AppTab to) =>
      Tween<double>(
        begin: from.index.toDouble(),
        end: to.index.toDouble(),
      ).animate(
        CurvedAnimation(
          parent: _pageAnimationController,
          curve: Curves.easeInOut,
        ),
      );

  @override
  void dispose() {
    _pageAnimationController.dispose();
    super.dispose();
  }

  void _onItemTapped(AppTab targetTab) {
    if (targetTab == _currentTab) return;
    setState(() {
      _previousTab = _currentTab;
      _currentTab = targetTab;
      _pageAnimation = _animationBetween(_previousTab, _currentTab);
    });
    _pageAnimationController.forward(from: 0);
    ref.read(mainScaffoldTabProvider.notifier).tab = targetTab;
  }

  Tween<Offset> _getEnterTween() => _currentTab.index > _previousTab.index
      ? Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
      : Tween<Offset>(begin: const Offset(-1, 0), end: Offset.zero);

  Tween<Offset> _getExitTween() => _currentTab.index > _previousTab.index
      ? Tween<Offset>(begin: const Offset(-1, 0), end: Offset.zero)
      : Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero);

  Widget _pageFor(AppTab tab) => switch (tab) {
    AppTab.home => const HomePage(),
    AppTab.profile => const ProfilePage(),
    AppTab.settings => const SettingsPage(),
  };

  @override
  Widget build(BuildContext context) {
    ref.listen<AppTab>(mainScaffoldTabProvider, (previous, next) {
      if (next != _currentTab) {
        setState(() {
          _previousTab = _currentTab;
          _currentTab = next;
          _pageAnimation = _animationBetween(_previousTab, _currentTab);
        });
        _pageAnimationController.forward(from: 0);
      }
    });

    final currentTab = ref.watch(mainScaffoldTabProvider);

    return Scaffold(
      extendBody: true,
      appBar: AppBar(
        animateColor: true,
        title: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'co',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.inversePrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              TextSpan(
                text: 'AIR',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  fontWeight: FontWeight.w300,
                ),
              ),
              TextSpan(
                text: 'ence',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.inversePrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (currentTab == AppTab.home)
            IconButton(
              icon: const Icon(Icons.grid_view_rounded),
              tooltip: 'Browse patterns',
              onPressed: () {
                ref.read(breathPageProvider.notifier).setFilterTags(const []);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const PatternLibraryPage(),
                  ),
                );
              },
            ),
        ],
      ),
      body: Stack(
        alignment: Alignment.topCenter,
        children: [
          AnimatedBackdrop(animation: _pageAnimation),
          RepaintBoundary(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              switchInCurve: Curves.easeInOut,
              switchOutCurve: Curves.easeInOut,
              transitionBuilder: (child, animation) {
                final isEntering = switch (child.key) {
                  ValueKey<AppTab>(:final AppTab value) => value == _currentTab,
                  _ => false,
                };
                if (isEntering) {
                  final enterTween = _getEnterTween();
                  return SlideTransition(
                    position: animation.drive(
                      enterTween.chain(CurveTween(curve: Curves.easeInOut)),
                    ),
                    child: child,
                  );
                } else {
                  final exitTween = _getExitTween();
                  return SlideTransition(
                    position: animation.drive(
                      exitTween.chain(CurveTween(curve: Curves.easeInOut)),
                    ),
                    child: child,
                  );
                }
              },
              child: SizedBox.expand(
                key: ValueKey<AppTab>(currentTab),
                child: _pageFor(currentTab),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: NotchedNavBar(
        currentIndex: currentTab.index,
        onTap: (index) {
          final tab = AppTab.values.elementAtOrNull(index);
          if (tab != null) _onItemTapped(tab);
        },
        items: [
          for (final tab in AppTab.values)
            BottomNavigationBarItem(
              icon: Icon(tab.icon),
              activeIcon: Icon(tab.activeIcon),
              label: tab.label,
            ),
        ],
      ),
    );
  }
}
