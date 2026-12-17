# Arquitectura de Pagos Nativos y Cartera Digital — DulceGestión Mobile V3.2.0

## Capas Implementadas
1. **Dominio (`lib/features/payments/domain/entities/saved_card.dart`):** `CardBrand`, `SavedCard`, `CardPreviewMetadata` (estrictamente enmascarado), `NativePaymentStage`, `NativePaymentCapabilities`.
2. **Infraestructura y Puente Nativo (`lib/features/payments/domain/services/payment_gateway_adapter.dart` + `MainActivity.kt`):**
   - `PaymentGatewayAdapter` desacoplado con `DisabledNativePaymentGatewayAdapter` como implementación segura por defecto en producción.
   - `NativePaymentBridge` sobre el canal dedicado `dulcegestion/native_payment` (`setSecureScreen` con `FLAG_SECURE` y `getCapabilities`), manteniendo intactos `dulcegestion/checkout`, `dulcegestion/google_auth` y `dulcegestion/delivery_location`.
3. **Estado (`lib/features/payments/presentation/providers/saved_cards_provider.dart`):** `SavedCardsNotifier` / `savedCardsProvider` para carga, selección, predeterminada y eliminación.
4. **Presentación (`lib/features/payments/presentation/`):**
   - Widgets: `AnimatedCardPreview` (giro 3D eje Y), `CardBrandBadge`, `PaymentButton` (anti doble pulsación), `SavedCardCarousel`.
   - Pantallas: `PaymentMethodsScreen`, `AddCardScreen`, `SavedCardsScreen`, `PaymentProcessingScreen`.
5. **Rutas (`app_routes.dart`, `app_router.dart`, `profile_screen.dart`):** `/payments/methods`, `/payments/add-card`, `/profile/cards` ("Mis tarjetas").
