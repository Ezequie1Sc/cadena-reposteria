# Gestión de Estado (Riverpod 2.x)

- **Core**: `sharedPreferencesProvider`, `preferencesServiceProvider`, `secureStorageServiceProvider`, `idempotencyManagerProvider`, `dioClientProvider`, `themeModeProvider`.
- **Autenticación**: `authProvider` (`NotifierProvider<AuthNotifier, AuthState>`) con estado reactivo para GoRouter y aislamiento de datos locales por `userId`.
- **Catálogo y sucursales**: `branchesProvider`, `selectedBranchIdProvider`, `activeBranchProvider`, `categoriesProvider`, `branchCatalogProvider`, `productDetailProvider`.
- **Carrito y favoritos**: `cartProvider` y `favoritesProvider`, persistidos localmente por cuenta (`dg_u_<userId>_*`).
- **Direcciones y pedidos**: `addressesProvider` (`AsyncNotifierProvider`), `activeOrdersProvider`, `pastOrdersProvider`, `orderTrackingProvider`, `ticketDetailProvider`.
- **Notificaciones**: `notificationsProvider` para eventos locales confirmados.
