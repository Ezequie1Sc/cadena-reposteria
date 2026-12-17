# Mapa de Navegación (`GoRouter`)

Implementado con `GoRouter` y `StatefulShellRoute.indexedStack` para preservar el estado de desplazamiento de las 5 pestañas principales:

- **Rutas públicas**: `/` (Splash), `/welcome`, `/login`, `/register`, `/verify-email`, `/forgot-password`.
- **Pestañas protegidas (Shell)**: `/home` (Inicio), `/catalog` (Explorar), `/cart` (Carrito con badge), `/orders` (Pedidos), `/profile` (Perfil).
- **Rutas secundarias protegidas**: `/product/:id`, `/favorites`, `/branches`, `/addresses`, `/addresses/form`, `/checkout`, `/order-confirmation/:id`, `/payments/spei/:orderId`, `/orders/:id`, `/tickets/:id`, `/notifications`, `/profile/edit`, `/profile/security`, `/settings`, `/help-legal`.

**Protección de rutas**: Si el usuario no está autenticado y navega a una ruta privada, `AuthNotifier.setPendingRedirect` guarda la ruta destino para restaurarla inmediatamente tras iniciar sesión.
