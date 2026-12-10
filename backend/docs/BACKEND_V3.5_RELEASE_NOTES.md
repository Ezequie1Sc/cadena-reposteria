# DulceGestión Backend V3.5.0 — Authentication & Payments

La API añade intercambio de ID token de Google, vinculación con contraseña y sesiones persistentes optativas. El acceso tradicional conserva su JWT corto y su forma de respuesta predeterminada. El cierre global y los cambios que incrementan session_version invalidan también las sesiones renovables.

Checkout Pro conserva el flujo de Orders de V3.4 y la recuperación histórica de preferencias. Una URL malformada devuelta por el proveedor recibe un error controlado 503. El consumidor móvil debe abrir checkout_url antes de esperar la conciliación.

## Orden de entrega

1. Verificar respaldo restaurable, head actual, permisos y ensayos en PostgreSQL aislado según [migración](DATABASE_MIGRATION_V3.5.md).
2. Aplicar la migración en el ambiente autorizado. Configurar los IDs de Google del ambiente y conservar la bandera de pagos acorde con la cuenta de prueba.
3. Desplegar el backend y comprobar /health, /health/database, login tradicional, registro, refresh y logout. Probar las credenciales de Angular existentes y el flujo móvil en dispositivo.
4. Antes de promover el servicio, completar el recorrido Google y Checkout Pro con cuentas de prueba oficiales. Comparar orden, pago, venta, inventario y ticket después del webhook y su reenvío. Supervisar 401, 409, 429, 503 y eventos financieros sin resolver.

Consultar el [contrato móvil](MOBILE_API_INTEGRATION_V3.5.md), la [configuración de Google](GOOGLE_AUTH_SETUP.md), la [guía de pagos](MERCADO_PAGO_CHECKOUT_GUIDE.md) y el [informe de pruebas](TEST_REPORT_V3.5.md).
