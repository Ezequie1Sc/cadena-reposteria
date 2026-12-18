# Informe Técnico Final — DulceGestión Mobile V3.1.2+8 (Checkout Reliability & Navigation)

## 1. Resumen Ejecutivo
Se completó la auditoría final e implementación de **DulceGestión Mobile V3.1.2+8**, alineada con el backend **FastAPI V3.5.1** (130 rutas y contrato `CheckoutResponse` completo), con 139 pruebas automatizadas aprobadas (`+15` respecto a la línea base de 124), análisis estático limpio (`0 issues`) y APK Debug compilado con Google OAuth (`GOOGLE_WEB_CLIENT_ID`), `API_BASE_URL=https://cadena-reposteria.onrender.com` y `APP_ENV=production`.

---

## 2. Cobertura de Pruebas de Regresión (139 / 139 Aprobadas)
- **Unitarias ([test/unit/v312_checkout_reliability_test.dart](test/unit/v312_checkout_reliability_test.dart)):**
  - Las 6 acciones oficiales del backend V3.5.1 (`ABRIR_CHECKOUT`, `RECUPERAR_CHECKOUT`, `CONSULTAR`, `FINALIZAR`, `RESERVA_VENCIDA`, `REVISION`).
  - Tolerancia a acciones desconocidas y campos ausentes.
  - Compras independientes dentro de una misma cuenta y aislamiento estricto entre cuentas distintas.
  - Migración segura de `purchase.v3` a `purchase.v4` conservando intentos pendientes/inciertos y claves de idempotencia (`key`, `payKey`).
  - Paridad exacta de autoridades HTTPS de Mercado Pago en Dart y Kotlin (`www.mercadopago.com.mx` y `www.mercadopago.com`).
  - Pago aprobado con pedido cancelado o reserva vencida nunca resulta en `FinancialState.approved`.
- **Widget y Experiencia Visual ([test/widgets/v312_purchase_and_visual_regression_test.dart](test/widgets/v312_purchase_and_visual_regression_test.dart)):**
  - Polling limitado a 3 reintentos automáticos incluso ante múltiples eventos `resumed`, con cancelación de timers al abandonar la pantalla.
  - Protección contra solicitudes simultáneas (`busy` guard).
  - Timeout / arranque en frío de Render diferenciado de rechazo financiero.
  - Pago aprobado con pedido aún pendiente en conciliación no muestra éxito verde.
  - Ausencia de redirecciones automáticas a `/payments/current` en `routerProvider`.
  - Verificación visual en `PaymentVisual`: sin mascota (`Image`), animación verde de éxito con marca de verificación blanca y círculos expansivos, respuesta háptica activada una sola vez por éxito, diferenciación de todos los estados financieros, y cero desbordamientos en `320x568` con escalado de texto al `200%` en modo claro y oscuro.

---

## 3. Verificación del APK Debug con Google OAuth (`aapt`)
- **Parámetros de compilación:**
  - `GOOGLE_WEB_CLIENT_ID`: extraído exclusivamente de `web.client_id` (longitud 72, sin exponer credenciales).
  - `API_BASE_URL`: `https://cadena-reposteria.onrender.com`
  - `APP_ENV`: `production`
- **Salida verificada de `aapt dump badging`:**
  - `package: name='com.dulcegestion.mobile' versionCode='8' versionName='3.1.2'`

---

## 4. Respaldo Previo Obligatorio (V3.1.1+7)
- **Archivo:** `respaldo-pre-V3.1.2.zip` (`389` archivos, `12,764,445 bytes`)
- **SHA-256:** `455F91EFB145CF748869BE204B50057CF8A819A65A3BD4CDEEFED4AD3A8E9647`

> **Nota:** No se modificó el backend, Supabase, Render, Google Cloud ni credenciales, ni se realizaron operaciones financieras externas.
