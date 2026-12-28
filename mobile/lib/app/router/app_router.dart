import '../../features/payments/data/commercial_payment.dart';
import '../../features/payments/presentation/screens/add_card_screen.dart';
import '../../features/payments/presentation/screens/payment_methods_screen.dart';
import '../../features/payments/presentation/screens/purchase_screen.dart';
import '../../features/payments/presentation/screens/saved_cards_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/utils/money.dart';
import '../../features/addresses/domain/entities/customer_address.dart';
import '../../features/addresses/presentation/screens/address_form_screen.dart';
import '../../features/addresses/presentation/screens/addresses_screen.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../../features/auth/presentation/screens/email_verification_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/branches/presentation/screens/branches_screen.dart';
import '../../features/cart/presentation/screens/cart_screen.dart';
import '../../features/catalog/presentation/screens/catalog_screen.dart';
import '../../features/checkout/presentation/screens/checkout_screen.dart';
import '../../features/checkout/presentation/screens/order_confirmation_screen.dart';
import '../../features/favorites/presentation/screens/favorites_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/notifications/presentation/screens/notifications_screen.dart';
import '../../features/onboarding/presentation/screens/welcome_screen.dart';
import '../../features/orders/presentation/screens/order_detail_screen.dart';
import '../../features/orders/presentation/screens/orders_screen.dart';
import '../../features/orders/presentation/screens/ticket_screen.dart';
import '../../features/payments/presentation/screens/spei_payment_screen.dart';
import '../../features/product_details/presentation/screens/product_detail_screen.dart';
import '../../features/profile/presentation/screens/edit_profile_screen.dart';
import '../../features/profile/presentation/screens/profile_screen.dart';
import '../../features/settings/presentation/screens/security_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import '../../features/splash/presentation/screens/splash_screen.dart';
import 'app_routes.dart';
import 'main_shell_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final rootNavigatorKey = GlobalKey<NavigatorState>();
  final authStatus = authProvider.select((auth) => auth.status);
  final refresh = ValueNotifier<int>(0);
  ref.listen(authStatus, (_, __) => refresh.value++);
  ref.listen(splashAnimationDoneProvider, (_, __) => refresh.value++);

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    refreshListenable: refresh,
    initialLocation: AppRoutes.splash,
    redirect: (context, state) {
      final auth = ref.read(authProvider);
      final loc = state.matchedLocation;
      const publicRoutes = {
        AppRoutes.splash,
        AppRoutes.welcome,
        AppRoutes.login,
        AppRoutes.register,
        AppRoutes.verifyEmail,
        AppRoutes.forgotPassword,
        // Información legal consultable antes de aceptar los términos.
        AppRoutes.helpLegal,
      };
      final isPublic = publicRoutes.contains(loc);

      if (auth.status == AuthStatus.initializing) {
        return loc == AppRoutes.splash ? null : AppRoutes.splash;
      }

      if (loc == AppRoutes.splash) {
        final splashDone = ref.read(splashAnimationDoneProvider);
        if (!splashDone) return null;
        return auth.isAuthenticated ? AppRoutes.home : AppRoutes.login;
      }

      if (!auth.isAuthenticated && !isPublic) {
        ref
            .read(authProvider.notifier)
            .setPendingRedirect(state.uri.toString());
        return AppRoutes.login;
      }

      if (auth.isAuthenticated &&
          (loc == AppRoutes.welcome ||
              loc == AppRoutes.login ||
              loc == AppRoutes.register)) {
        return AppRoutes.home;
      }

      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.splash,
        builder: (_, __) => const SplashScreen(),
      ),
      GoRoute(
        path: AppRoutes.welcome,
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 460),
          reverseTransitionDuration: const Duration(milliseconds: 300),
          child: const WelcomeScreen(),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            if (MediaQuery.disableAnimationsOf(context)) return child;
            final fade = CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            );
            return FadeTransition(opacity: fade, child: child);
          },
        ),
      ),
      // Login y Register comparten la misma página: al alternar entre ellas
      // el lienzo de autenticación se conserva y se transforma en sitio.
      GoRoute(
        path: AppRoutes.login,
        pageBuilder: (context, state) => _authPage(const LoginScreen()),
      ),
      GoRoute(
        path: AppRoutes.register,
        pageBuilder: (context, state) => _authPage(const RegisterScreen()),
      ),
      GoRoute(
        path: AppRoutes.verifyEmail,
        builder: (_, state) => EmailVerificationScreen(
          email: (state.extra as String?) ?? '',
        ),
      ),
      GoRoute(
        path: AppRoutes.forgotPassword,
        builder: (_, __) => const ForgotPasswordScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, __, shell) => MainShellScreen(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (_, __) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.catalog,
                builder: (_, __) => const CatalogScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.cart,
                builder: (_, __) => const CartScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.orders,
                builder: (_, __) => const OrdersScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                builder: (_, __) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/product/:id',
        builder: (_, state) => ProductDetailScreen(
          heroTag: state.extra is String ? state.extra as String : null,
          productId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: AppRoutes.favorites,
        builder: (_, __) => const FavoritesScreen(),
      ),
      GoRoute(
        path: AppRoutes.branches,
        builder: (_, __) => const BranchesScreen(),
      ),
      GoRoute(
        path: AppRoutes.addresses,
        // extra: true (seleccionar) o el ID de la dirección ya elegida.
        builder: (_, state) => AddressesScreen(
          selectionMode: state.extra == true || state.extra is int,
          selectedId: state.extra is int ? state.extra as int : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.addressForm,
        builder: (_, state) => AddressFormScreen(
          startLocation: state.extra == true,
          startMap: state.extra == 'map',
          existing: state.extra is CustomerAddress
              ? state.extra as CustomerAddress
              : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.purchase,
        pageBuilder: (_, state) {
          final extra = state.extra;
          final screen = extra is PurchaseRouteArgs
              ? PurchaseScreen(
                  start: extra.start,
                  attemptId: extra.attemptId,
                  orderId: extra.orderId,
                )
              : PurchaseScreen(start: extra == true);
          if (!screen.start) {
            return MaterialPage<Object?>(key: state.pageKey, child: screen);
          }
          // Inicio de compra: página transparente sobre el checkout para que
          // la animación del botón de pago continúe sin pantalla intermedia.
          return CustomTransitionPage<Object?>(
            key: state.pageKey,
            opaque: false,
            transitionDuration: const Duration(milliseconds: 220),
            reverseTransitionDuration: const Duration(milliseconds: 180),
            transitionsBuilder: (_, animation, __, child) =>
                FadeTransition(opacity: animation, child: child),
            child: screen,
          );
        },
      ),
      GoRoute(
        path: AppRoutes.paymentMethods,
        builder: (_, state) => PaymentMethodsScreen(
          amountLabel:
              state.extra is String ? state.extra as String : '\$0.00 MXN',
        ),
      ),
      GoRoute(
        path: AppRoutes.addCard,
        builder: (_, state) => AddCardScreen(
          amountLabel: state.extra is String ? state.extra as String : null,
        ),
      ),
      GoRoute(
        path: AppRoutes.savedCards,
        builder: (_, __) => const SavedCardsScreen(),
      ),
      GoRoute(
        path: AppRoutes.checkout,
        builder: (_, __) => const CheckoutScreen(),
      ),
      GoRoute(
        path: '/order-confirmation/:id',
        builder: (_, state) {
          final extra = state.extra as Map<String, dynamic>?;
          if (extra == null ||
              !{'SPEI', 'CONTRA_ENTREGA'}.contains(extra['paymentMethod'])) {
            return OrderDetailScreen(
              orderId: int.parse(state.pathParameters['id']!),
            );
          }
          return OrderConfirmationScreen(
            orderId: int.parse(state.pathParameters['id']!),
            paymentMethod: extra['paymentMethod']?.toString() ?? 'SPEI',
            total: Money.parse(extra['total']),
            modality: extra['modality']?.toString() ?? 'RECOGIDA',
          );
        },
      ),
      GoRoute(
        path: '/payments/spei/:orderId',
        builder: (_, state) => SpeiPaymentScreen(
          orderId: int.parse(state.pathParameters['orderId']!),
          amount: Money.parse(state.extra),
        ),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (_, state) => OrderDetailScreen(
          orderId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/tickets/:id',
        builder: (_, state) => TicketScreen(
          ticketId: int.parse(state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: AppRoutes.notifications,
        builder: (_, __) => const NotificationsScreen(),
      ),
      GoRoute(
        path: AppRoutes.editProfile,
        builder: (_, __) => const EditProfileScreen(),
      ),
      GoRoute(
        path: AppRoutes.security,
        builder: (_, __) => const SecurityScreen(),
      ),
      GoRoute(
        path: AppRoutes.settings,
        builder: (_, __) => const SettingsScreen(),
      ),
      GoRoute(
        path: AppRoutes.helpLegal,
        builder: (_, __) => const HelpAndLegalScreen(),
      ),
    ],
  );
  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

/// Página única de autenticación (ver el lienzo compartido `AuthShell`).
CustomTransitionPage<void> _authPage(Widget child) {
  return CustomTransitionPage<void>(
    key: const ValueKey('auth-shell-page'),
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
        child: child,
      );
    },
  );
}
