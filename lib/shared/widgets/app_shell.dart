import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_colors.dart';
import '../../core/router/navigation_history_manager.dart';
import '../../core/services/app_update_service.dart';
import '../../features/feed/providers/feed_provider.dart';
import '../../features/onboarding/widgets/interactive_onboarding_overlay.dart';
import 'app_update_dialog.dart';
import 'wh_quick_add_fab.dart';

class AppShell extends ConsumerStatefulWidget {
  final Widget child;
  const AppShell({super.key, required this.child});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _currentIndex = 0;
  String? _lastRecordedRoute;
  Timer? _updateStaggerTimer;

  @override
  void initState() {
    super.initState();
    _updateStaggerTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted) _checkAutoUpdate();
    });
  }

  @override
  void dispose() {
    _updateStaggerTimer?.cancel();
    super.dispose();
  }

  Future<void> _checkAutoUpdate() async {
    final updateService = ref.read(appUpdateServiceProvider);
    if (updateService.hasPromptedThisSession) return;

    final info = await updateService.checkUpdate();
    if (!mounted || info == null || !info.updateAvailable) return;

    updateService.markPrompted();
    AppUpdateDialog.show(context, info: info, updateService: updateService);
  }

  static const List<_NavItem> _navItems = [
    _NavItem(label: 'Home', icon: Icons.home_outlined, activeIcon: Icons.home_rounded, route: '/feed'),
    _NavItem(label: 'MindLens', icon: Icons.psychology_outlined, activeIcon: Icons.psychology_rounded, route: '/mindlens'),
    _NavItem(label: 'Entries', icon: Icons.movie_creation_outlined, activeIcon: Icons.movie_creation_rounded, route: '/entries'),
    _NavItem(label: 'Search', icon: Icons.search_outlined, activeIcon: Icons.search_rounded, route: '/search'),
    _NavItem(label: 'Profile', icon: Icons.person_outline_rounded, activeIcon: Icons.person_rounded, route: '/profile'),
  ];

  void _onItemTapped(int index) {
    if (_currentIndex == index) {
      if (index == 0) {
        // Tapping Home while already on Home scrolls to top and triggers refresh!
        ref.read(feedRefreshTriggerProvider.notifier).state++;
      }
      return;
    }
    final targetRoute = _navItems[index].route;
    if (targetRoute == '/feed') {
      ref.read(navigationHistoryProvider).clear();
      ref.read(feedProvider.notifier).onArrivedAtFeed();
    }
    setState(() => _currentIndex = index);
    context.go(targetRoute);
  }

  int _routeToIndex(String location) {
    for (var i = 0; i < _navItems.length; i++) {
      if (location.startsWith(_navItems[i].route)) return i;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final location = GoRouterState.of(context).matchedLocation;
    _currentIndex = _routeToIndex(location);

    if (_lastRecordedRoute != location) {
      final prev = _lastRecordedRoute;
      _lastRecordedRoute = location;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(navigationHistoryProvider).recordLocation(location);
          if (location == '/feed' && prev != null && prev != '/feed') {
            ref.read(feedProvider.notifier).onArrivedAtFeed();
          }
        }
      });
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        ref.read(navigationHistoryProvider).handleBack(context);
      },
      child: Stack(
        children: [
          Scaffold(
            body: Stack(
              children: [
                widget.child,
                if (location != '/search') const WHQuickAddFAB(),
              ],
            ),
            bottomNavigationBar: Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border, width: 1)),
              ),
              child: BottomNavigationBar(
                currentIndex: _currentIndex,
                onTap: _onItemTapped,
                items: _navItems
                    .map(
                      (item) => BottomNavigationBarItem(
                        icon: Icon(item.icon),
                        activeIcon: Icon(item.activeIcon),
                        label: item.label,
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
          const InteractiveOnboardingOverlay(),
        ],
      ),
    );
}
}

class _NavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;
  final String route;

  const _NavItem({
    required this.label,
    required this.icon,
    required this.activeIcon,
    required this.route,
  });
}
