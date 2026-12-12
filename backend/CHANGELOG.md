# Comparación técnica V3.1 → V3.2

| Hallazgo y gravedad | Causa y ubicación | Resolución y evidencia |
|---|---|---|
| Rendimiento medido, listado de personal | staff/service.py consultaba acceso para la representación y de nuevo para el estado de cada fila | La página carga permisos por conjunto. De 202 a 3 sentencias para 100 empleados. test_performance32 protege el presupuesto. |
| Autorización, alta prioridad | core/auth.py dependía de prefijos y staff/service.py concedía permisos ante una fila ausente | Dependencias operativas por router, contexto de empleado por solicitud y validación explícita del permiso. La migración convierte la compatibilidad histórica en filas persistentes. Las altas nuevas parten sin permisos por defecto. |
| Aislamiento, alta prioridad | pos/routes.py consultaba sesiones por sucursal y POS podía reproducir un movimiento antes de revisar su ámbito | El empleado consulta turnos propios. El administrador supervisa todos. La prueba de caja privada revoca operar_caja y comprueba el rechazo del reintento. |
| Inventario y precio, rendimiento medido | inventory/commercial.py y orders/service.py hacían búsquedas y bloqueos por artículo | Lecturas por ID de producto e inventario en orden estable. Las escrituras preservan la trazabilidad. La prueba de última unidad utiliza dos conexiones. Véanse los carritos de 1–100 artículos en PERFORMANCE_REPORT.md. |
| Cotización, defecto funcional confirmado | mobile/service.py comparaba existencias exactas como condición comercial | Se compara la oferta con disponibilidad suficiente bajo bloqueo. La regresión cubre 20 → 19 y compra de 2 unidades, con saldo 17. |
| Enrutamiento, riesgo de contención | Se conservaba una transacción durante el HTTP de cada sucursal | Prefiltro conjunto de stock, liberación de la transacción, un cliente HTTP por solicitud, presupuesto temporal y revalidación de identidad y condiciones. Falta medir con el proveedor contratado. |
| Seguimiento móvil, rendimiento | mobile/routes.py invocaba el detalle por pedido | Paginación por propiedad/asignación, consulta combinada y carga de eventos por conjunto. Dos consultas de servicio en páginas de 1, 10 y 50. |
| Riesgo financiero con datos históricos | El JOIN de canales multiplicaba una venta al existir pagos en distintos estados | La agregación usa una fila por venta y calcula devolución y neto en SQL. Una regresión inserta un pago reembolsado junto a uno aprobado. El índice histórico ya protege los pagos activos. |
| Tickets y consulta histórica | Se reconstruían relaciones por ticket y no se mostraban devoluciones POS acumuladas | Lectura agrupada de pagos, métodos, snapshots y devoluciones. El ticket original conserva los importes emitidos. |
| Expiración y auditoría | El trabajo por lotes dependía del ID de un administrador y varios barridos podían competir | Bloqueo transaccional de lote, origen SISTEMA, límite 1–100 y registro sin usuario humano. La prueba concurrente comprueba liberación única. |
| Instalación, bloqueo confirmado en base sintética | La revisión histórica inicial presupone tablas y la base local podía carecer de métodos | Esquema inicial versionado para bases vacías y migraciones reales en una transacción. Inicializador de métodos por código sin sobrescribir estados. Prueba HTTP completa sobre esa base. |
| Compatibilidad de desarrollo | Starlette usaba la ruta obsoleta de HTTPX para TestClient | httpx2 solo en desarrollo. Suite final sin advertencias y pip check limpio. |

Los resultados de rendimiento corresponden a los casos y tamaños medidos. Las decisiones pendientes de operación y los límites de proveedores están en BACKEND_GAPS.md.

# V3.6.1 — Recuperación nativa y confiabilidad

- Se conservaron las rutas y contratos existentes y se añadieron recuperación por clave para pagos nativos y altas de tarjetas.
- La habilitación de pagos nativos y cartera se evalúa por capacidades independientes.
- Los intentos financieros y tarjetas históricas requieren contexto inequívoco; los contextos ambiguos se derivan a revisión.
- Se añadió la capacidad de conciliar operaciones existentes aunque se suspendan nuevas altas o cobros.

# V3.6.2 — Arquitectura financiera multiaplicación

- Se incorporaron perfiles financieros tipados e inmutables (`PaymentProfile`) y un registro centralizado sin estado global mutable (`PaymentProfileRegistry`) para aislar **Checkout Pro (`MP_PRO_*`)** y **Checkout API (`MP_NATIVE_*`)**.
- Se eliminó toda herencia implícita de credenciales históricas hacia Checkout API; Checkout Pro conserva compatibilidad temporal con `MERCADO_PAGO_*` cuando no hay mezcla parcial con `MP_PRO_*`.
- Se eliminó el fallback implícito de firma HMAC en `verify_signature()` y se separó la conciliación (webhooks y recuperación) de los flags de creación en ambos productos.
- Se persistió `solicitud_orden.contexto` en todos los nuevos intentos de Checkout Pro y Checkout API, y se añadió la QA Allowlist controlada por servidor (`MERCADO_PAGO_NATIVE_QA_RESTRICTED`, `MERCADO_PAGO_NATIVE_QA_ALLOWLIST`).
- Se conservó el esquema PostgreSQL (`d36000100001`), las 139 rutas y 180 operaciones OpenAPI, y los bloqueos de homologación externa (`ANDROID_ORDERS_VALIDATED = False`, `CUSTOMERS_CARDS_VALIDATED = False`).
- OpenAPI y documentación técnica fueron exportados y conciliados para el perfil local V3.6.1.
- El despliegue automático de pagos reales permanece deshabilitado; la homologación requiere un ambiente aislado y credenciales de prueba.
- Validación final sobre PostgreSQL 18.6 aislado: 1,883 pruebas aprobadas, cero omisiones.
# V3.6.1 — Recuperación de pagos y cartera

Dos consultas autenticadas recuperan el resultado por clave UUID. La homologación local exige comercio, aplicación y ambiente identificados. [Notas de versión](docs/BACKEND_V3.6.1_RELEASE_NOTES.md)
