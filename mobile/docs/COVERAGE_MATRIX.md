# Matriz de Cobertura vs. Requisitos Oficiales (Proyecto Dual ITESCAM)

| Requisito oficial | Módulo / Pantalla Flutter | Estado |
|---|---|---|
| Registro de cliente (nombre, teléfono, correo) | `RegisterScreen` + `POST /auth/register` | Implementado, pendiente de verificación local |
| Inicio de sesión y gestión de perfil | `LoginScreen`, `ProfileScreen`, `EditProfileScreen`, `SecurityScreen` | Implementado, pendiente de verificación local |
| Venta en línea y catálogo por sucursal | `HomeScreen`, `CatalogScreen`, `ProductDetailScreen`, `BranchesScreen` | Implementado, pendiente de verificación local |
| Sugerir / consultar sucursales cercanas | `BranchesRepository.getNearbyBranches` (`/sucursales-cercanas`) | Implementado, pendiente de verificación local |
| Carrito de compras y cotización | `CartScreen`, `CheckoutScreen` (`/movil/cotizaciones`) | Implementado, pendiente de verificación local |
| Recogida en sucursal y entrega a domicilio | `CheckoutScreen`, `AddressesScreen`, `AddressFormScreen` | Implementado, pendiente de verificación local |
| Medios de pago (SPEI y contra entrega) | `CheckoutScreen`, `SpeiPaymentScreen` (`/pagos`) | Implementado, pendiente de verificación local |
| Pago con tarjeta bancaria remota | — | Bloqueado por el backend (sin adquirente real) |
| Tickets comerciales | `TicketScreen` (`/tickets/{id}`) | Implementado, pendiente de verificación local |
| Facturación CFDI timbrada | — | Bloqueado por el backend (solo solicitud sin timbrado PAC) |
| Panel administrativo / POS / reportes / inventario | — | Fuera del alcance (exclusivo de paneles web Angular 22) |
