import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/cart/presentation/providers/cart_provider.dart';
import '../../shared/widgets/navigation/app_navigation.dart';
import '../theme/v5_design_system.dart';

class MainShellScreen extends ConsumerWidget {
  const MainShellScreen({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cartCount = ref.watch(cartProvider.select((c) => c.totalUnits));
    final size = MediaQuery.sizeOf(context);
    final useRail = size.width >= AppRailNavigation.minWidth &&
        size.height >= AppRailNavigation.minHeight;
    void selectDestination(int index) {
      navigationShell.goBranch(
        index,
        initialLocation: index == navigationShell.currentIndex,
      );
    }

    return PopScope(
      canPop: navigationShell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && navigationShell.currentIndex != 0) {
          selectDestination(0);
        }
      },
      child: Scaffold(
        body: Row(
          children: [
            if (useRail)
              AppRailNavigation(
                currentIndex: navigationShell.currentIndex,
                onTap: selectDestination,
                cartCount: cartCount,
              ),
            Expanded(
              key: const ValueKey('commerce-content'),
              child: navigationShell,
            ),
          ],
        ),
        bottomNavigationBar: useRail
            ? null
            : AppBottomNavigation(
                cartCount: cartCount,
                currentIndex: navigationShell.currentIndex,
                onTap: selectDestination,
                // El Home usa fondo crema en modo claro.
                backgroundColor: navigationShell.currentIndex == 0 &&
                        Theme.of(context).brightness == Brightness.light
                    ? V5Colors.homeCream
                    : null,
              ),
      ),
    );
  }
}
