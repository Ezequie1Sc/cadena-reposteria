# Plan de Homologación Real Sandbox — DulceGestión Mobile V3.2.2+11

**Estado:** Pendiente de ejecución manual por el propietario en dispositivo físico Android con cuentas QA autorizadas (`cliente.qa01@example.com`, `cliente.qa02@example.com`) y tarjetas de prueba oficiales de Mercado Pago México.

## Matriz de Escenarios
- **Escenario A (Instalación):** Instalar `DulceGestión QA` (`com.dulcegestion.mobile.staging`) junto a `DulceGestión` (`com.dulcegestion.mobile`). Confirmar banner `STAGING` y conexión exclusiva a `https://dulcegestion-staging.onrender.com`.
- **Escenario B (Autenticación):** Iniciar sesión con correo/contraseña QA01. Verificar `GET /movil/pagos/capacidades`: `pagos_nativos=true`, `tarjetas_guardadas=true`, `checkout_pro=false`.
- **Escenario C (Cartera digital):** Registrar tarjeta Visa de prueba, registrar Mastercard de prueba, establecer predeterminada, eliminar tarjeta y confirmar persistencia tras reinicio.
- **Escenario D (Pago con tarjeta nueva):** Cotizar, confirmar pedido, capturar tarjeta de prueba en `MercadoPagoCardCaptureActivity` (`PCIFieldState`), generar token, ejecutar pago Sandbox, verificar pedido/reserva/inventario y ausencia de doble cobro.
- **Escenario E (Pago con tarjeta guardada):** Seleccionar tarjeta guardada, capturar CVV en campo PCI oficial, generar token nuevo y confirmar conciliación.
- **Escenario F (Errores y recuperación):** Tarjeta rechazada, cancelación, timeout, cierre forzado, reinicio y recuperación vía `GET /movil/pedidos/{oid}/pagos-nativos/recuperacion` y `GET /movil/cartera/tarjetas/recuperacion`.
- **Escenario G (Webhooks):** Verificar recepción, firma, idempotencia y consistencia de pedido/pago/reserva/inventario en Staging.
