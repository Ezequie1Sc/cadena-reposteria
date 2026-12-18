# Informe Técnico de Implementación — DulceGestión Mobile V3.0.1 Editorial

## 1. Resumen Ejecutivo
**DulceGestión Mobile V3.0.1 Editorial (`3.0.1+4`)** corrige las 12 pruebas fallidas y las 5 observaciones de `flutter analyze` detectadas en la auditoría de V3.0, manteniendo intactos el backend FastAPI V3.4.0, los contratos API y la arquitectura Riverpod + GoRouter existente.

## 2. Correcciones Realizadas frente a V3.0

| Área | Diagnóstico V3.0 | Corrección V3.0.1 Editorial |
| :--- | :--- | :--- |
| **Tipografías** | `google_fonts` fallaba sin internet/en pruebas por falta de `Baloo2-*.ttf` y `Poppins-*.ttf` locales. | Incorporados 4 pesos oficiales de **Baloo 2** y **Poppins** + licencias `OFL.txt` en `assets/fonts/baloo2/` y `assets/fonts/poppins/`. Declarados en `pubspec.yaml`, retirada dependencia `google_fonts` y reconstruido `AppTypography` con `TextStyle(fontFamily: ...)`. |
| **Iconos de categorías** | `cake` tenía prioridad sobre `cupcake`; `te` coincidía con `temporada` y `gluten`. | Nuevo resolvedor por tokens y palabras completas en `AppAssets.categoryIconForName` priorizando frases específicas (`chocolate caliente`) y `cupcake` sobre `cake`, con fallback seguro a `category_default.svg`. |
| **Google Sign-In** | `UnsupportedGoogleSignInAdapter.authenticate()` lanzaba `AppException` de forma síncrona. | Marcado como `async` para entregar el rechazo mediante `Future` sin simular sesiones ni inventar endpoints. |
| **Carrusel Home** | Desbordamientos de 321 px horizontal (`app_images.dart:397`) y 3.0 px vertical (`app_images.dart:337`) a 200 % de texto. | `LayoutBuilder` adaptativo, altura dinámica acorde al escalado de texto y `Flexible` en el CTA `Explorar catálogo` con clave estable `ValueKey('home-banner-cta')`. |
| **Home y Categorías** | Mascota en saludo principal, `CategoryCircleItem` circulares, skeleton de categorías desbordaba 2 px en 320 dp. | Saludo editorial limpio sin mascota (`Descubre postres artesanales para cada ocasión.`), filtros horizontales tipo cápsula (`CategoryCard`) bajo `¿Qué se te antoja?`, skeleton horizontal scrollable y título `Descubre nuestros productos`. |
| **Navegación inferior** | Segunda pestaña etiquetada como `Categorías`. | Actualizada a `Productos` con icono oficial `category_all.svg` en `app_navigation.dart`. |
| **Tarjetas de pedidos** | `OrderCard` desbordaba 214 px (texto 200 %) y 5.6 px (320 dp) por `Text('Consultar pedido')` sin `Expanded`. | `Expanded` en el pie de tarjeta y `softWrap: true` en `PriceText` y `_StatusPill`, conservando el folio completo para el backend y portapapeles. |
| **GPS opcional** | Mensaje de `timeout` contenía `'manualmente'`, rompiendo la expectativa de `premium_checkout_test.dart:208`. | Mensaje diferenciado para `timeout` invitando a reintentar o escribir el domicilio/mapa, manejo de `TimeoutException` y conservación del formulario. |
| **Rutas comerciales** | Encabezado y tarjeta duplicaban el texto `'Método de pago'`, causando ambigüedad en `tap()` en claro y oscuro. | Encabezado de sección renombrado a `'Pago'` y tarjeta interactiva conservada con `title: 'Método de pago'` y `ValueKey('checkout-payment-method-card')`. |
| **Flutter Analyze** | 1 warning (`unused_result`) y 4 infos (`prefer_const_constructors`, `prefer_final_locals`). | Corregidas las 5 causas raíz sin usar `ignore_for_file`. |
