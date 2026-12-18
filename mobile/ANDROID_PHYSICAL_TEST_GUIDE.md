# Guía de Pruebas en Dispositivo Android Físico — DulceGestión Mobile V3.1.0

## 1. Prerrequisitos
- Flutter SDK `>= 3.22.0` (recomendado `3.44.1`), Dart `>= 3.4.0`.
- Dispositivo Android físico con Android 8.0+ (API 26+) y Google Play Services actualizado.
- Backend FastAPI **V3.5.0** ejecutándose en `API_BASE_URL` con `GOOGLE_CLIENT_IDS` y credenciales de Mercado Pago configuradas.

## 2. Validación Local Previa
```bash
flutter pub get
flutter analyze
flutter test
```

## 3. Instalación en Android Físico
```bash
flutter run --release \
  --dart-define=API_BASE_URL=https://cadena-reposteria.onrender.com \
  --dart-define=GOOGLE_WEB_CLIENT_ID=TU_WEB_CLIENT_ID.apps.googleusercontent.com
```

## 4. Checklist de Validación Manual

### A. Arranque y Navegación Base
- [ ] Splash único borgoña `#6D0D1A` con mascota centrada, sin pantalla intermedia duplicada.
- [ ] Home con SafeArea, carrusel de 6 banners con flecha circular y categorías dinámicas.

### B. Autenticación y Sesiones Persistentes
- [ ] Login tradicional con correo/contraseña: cerrar completamente la app y reabrir → la sesión se restaura sin pedir credenciales.
- [ ] Botón oficial «Continuar con Google» en Login y Registro → abre selector de cuentas Android Credential Manager y autentica contra `POST /auth/google`.
- [ ] Cuenta existente con contraseña intentando entrar con Google → aparece el modal **Vincular cuenta con Google** (HTTP 409) y completa `POST /auth/google/link`.
- [ ] Perfil → **Seguridad y sesiones**: lista sesiones reales con fechas de inicio, actividad y vencimiento, insignia «Sesión actual», revocación individual y «Cerrar sesión en todos los dispositivos».

### C. Mercado Pago Checkout Pro y Pantallas Transaccionales
- [ ] Seleccionar Mercado Pago en Checkout → pulsar «Continuar al pago» → se abre **Chrome Custom Tabs** (barra borgoña) o navegador externo en la URL de Checkout Pro (producción o sandbox).
- [ ] Verificar en logcat (`adb logcat | grep DG-CheckoutPro` en build debug) las etapas `checkout_pro_post`, `checkout_pro_launch`, `app_resumed` y `checkout_pro_get` sin ningún token impreso.
- [ ] Completar pago aprobado en sandbox → volver a la app → se confirma `APROBADO` y se dispara la animación verde **«¡Pago exitoso!»** con check blanco y vibración háptica.
- [ ] Probar pago rechazado/cancelado/pendiente → confirmar que ninguna pantalla financiera muestra mascota y nunca aparece la pantalla verde sin `APROBADO`.

### D. Detalle de Producto y Seguimiento
- [ ] Abrir un producto → verificar proporción de imagen, toque para ampliar (`InteractiveViewer`), categoría, precio MXN, stock, selector compacto de cantidad y `Referencia: SKU` discreta al pie.
- [ ] Abrir un pedido con folio largo (`PED-...`) → verificar abreviatura en una sola línea, botón copiar y diálogo «Ver folio completo».
