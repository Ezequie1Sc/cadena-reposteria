# Compatibilidad 3DS 2.0 en Android — DulceGestión Mobile V3.2.1

- **Estado actual en Backend V3.6.0:** `PaymentCapabilities.autenticacion_adicional` devuelve `const: "NO_DISPONIBLE"`.
- **Estado en Flutter / Android:** `NativePaymentCapabilities.isThreeDsAvailable` evalúa dinámicamente este campo y mantiene 3DS deshabilitado (`false`). `NativePaymentChannelHandler.kt` reporta `threeDsSupported: false`.
- **Restricciones respetadas:** No se asume compatibilidad de iframes web en Android, no se inventan endpoints de continuación y no se abren URLs arbitrarias.
- **Estado:** `DESHABILITADO EN PRODUCCIÓN` / `PENDIENTE DE HOMOLOGACIÓN EXTERNA`.
