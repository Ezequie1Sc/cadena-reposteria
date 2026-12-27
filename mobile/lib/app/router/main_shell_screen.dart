import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/cart/presentation/providers/cart_provider.dart';
import '../../shared/widgets/navigation/app_navigation.dart';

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
        // La barra flota sobre el contenido; el cuerpo recibe su altura como
        // padding inferior en MediaQuery.
        extendBody: !useRail,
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
              // Inicio deja pasar el contenido bajo la barra y reserva el
              // espacio al final de su scroll; el resto de secciones conserva
              // el hueco inferior. Misma estructura en todas las secciones
              // para no reconstruir las ramas.
              child: Builder(
                builder: (context) {
                  final floatsOverContent =
                      const {0, 1, 3}.contains(navigationShell.currentIndex);
                  final inset = MediaQuery.paddingOf(context).bottom;
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom: floatsOverContent || useRail ? 0 : inset,
                    ),
                    child: MediaQuery.removePadding(
                      context: context,
                      removeBottom: !floatsOverContent && !useRail,
                      child: navigationShell,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        bottomNavigationBar: useRail
            ? null
            : AppBottomNavigation(
                cartCount: cartCount,
                currentIndex: navigationShell.currentIndex,
                onTap: selectDestination,
              ),
      ),
    );
  }
}
