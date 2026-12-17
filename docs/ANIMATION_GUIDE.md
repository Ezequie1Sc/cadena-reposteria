# Guía de Animaciones y Microinteracciones

Todas las duraciones se centralizan en `AppDurations` y respetan `MediaQuery.disableAnimations` (movimiento reducido):
- **Microinteracciones**: `160 ms` (`AppDurations.micro`) — escala de favoritos (`FavoriteButton`), selector de cantidad (`AnimatedSwitcher`), cambio de chips de categoría (`AnimatedContainer`), badge animado del carrito (`CartBadge`).
- **Componentes y toasts**: `220 ms` (`AppDurations.component`) — entrada/salida `SlideTransition` + `FadeTransition` en `AppToast`.
- **Transiciones de pantalla**: `280 ms` (`AppDurations.screen`) — entrada progresiva en `WelcomeScreen`, `Hero` de imágenes desde catálogo/inicio hacia `ProductDetailScreen`.
- **Splash y confirmación**: `350 ms` (`splashFade`) sin esperas artificiales; `450 ms` (`confirmation`) con `TweenAnimationBuilder` en `OrderConfirmationScreen`.
