# Matriz de aceptación local

| Propiedad | Evidencia | Límite |
|---|---|---|
| Carrera de pago y alta en ambas direcciones | test_decision_under_contention verifica bloqueo real con pg_blocking_pids, repetición, estado persistido y llamadas al proveedor simulado | PostgreSQL local, proveedor simulado |
| UUID nunca recibido, tardío, cambio de perfil y QA | test_resolution_http_and_late_request y test_terminal_retention_and_scope | El cliente debe guardar el contexto antes del POST |
| Respuesta perdida o incierta | test_native_attempt_keeps_single_charge, test_signed_native_webhook_recovers_unidentified_order y test_native_wallet | Sin conciliación externa ni prueba de dispositivo |
| Consentimiento y uso de tokens | test_rejection_requires_new_key_and_token y test_same_token_different_operation | El cliente controla la confirmación humana del pago |
| Webhook contra resolución y conciliación | test_checkout_pro_concurrent_attempts_and_webhooks con native_resolution y native_reconcile | Se prueba la aplicación transaccional del evento y se prueba la firma por separado |
| Reserva, venta, ticket y stock | Escenarios active, race, delivery, sold_out, native_late y native_distinct | Sin medición de carga ni garantías externas |
| Instalación y conservación | test_instalacion32, test_migracion33, test_upgrade31 y downgrade bloqueado con datos | Falta réplica representativa de Staging |
| Contrato | test_current_openapi_artifacts_match_full_application y comparación de perfiles | No sustituye pruebas del consumidor |
| Entrega | scripts/verify_release_363.py exige igualdad de inventario, CRC, bytes y filtro | Sin garantía absoluta de ausencia de secretos |

Se acepta el alcance local probado. Quedan abiertos el cierre operativo de referencias antiguas sin identidad verificable, aplicaciones Android, homologación, revisión humana independiente, validación de permisos reales y verificación actual de avisos de dependencias.

## Cobertura por dominio

Resultados locales aprobados según [JUnit](TEST_REPORT_V3.6.3-junit.xml). Cada familia identifica módulos de implementación y pruebas por nombre de archivo. QA revisa la regresión general. Las asignaciones son roles propuestos. Todas requieren auditoría independiente y validación posterior en Staging. Ninguna autoriza Production.

| Requisito | Implementación | Pruebas .py | Aceptación | Riesgo o dependencia | Responsable |
|---|---|---|---|---|---|
| Autenticación, rotación y revocación | core/jwt.py, auth/sessions.py | test_jwt, test_sesiones35, test_auth | Local | Claves y expiración efectiva | Seguridad |
| Google y vinculación | auth/google.py | test_auth_v35 | Local simulado | OAuth remoto y nonce | Identidad |
| RBAC y sucursales | core/permissions.py, staff | test_permissions, test_staff_branch_scope, test_branch_routes | Local | Roles reales | Seguridad |
| Registro, clientes y empleados | customers, employees, administracion | test_customer_registration, test_employee_service, test_acceso_presencial | Local y PG | Correo y activación | Operaciones |
| Catálogo, categorías e imágenes | products, categories, administracion/images.py | test_product_routes, test_category_service, test_webp | Local | Storage y archivos reales | Catálogo |
| Administración e importación | administracion | test_acceso_presencial | Regresión local | Verificar plantillas del negocio en Staging | Administración |
| Inventario | inventory | test_inventory_service, test_stock_concurrency | PG local | Contención de carga real | DBA |
| POS, venta y ticket | pos, sales, tickets | test_pos_migrado, test_pos_v3, test_workflows | Local y PG | Dispositivos y caja real | Operaciones |
| Cotización, pedidos, reservas y entrega | mobile/service.py, orders | test_mobile, test_orders, test_order_service | Local | Tarifas y distancias remotas | Comercio |
| Checkout Pro y eventos | payments/checkout.py | test_checkout_pro, test_commerce_concurrency | PG y simulación | Proveedor real | Finanzas |
| SPEI y contra entrega | mobile/operations.py | test_mobile | Local | Conciliación bancaria y repartidor | Finanzas |
| Pagos, tarjetas y recuperación | payments/native_routes.py y financial_keys.py | test_native_orders, test_native_wallet, test_financial_resolution | PG y simulación | Android y homologación bloqueados | Móvil y finanzas |
| Migraciones, privilegios | alembic/versions | test_migracion33, test_instalacion32 | PG local | Roles de destino | DBA |
| Disponibilidad y rendimiento | db/session.py, reports | test_performance32 | Local | Sin prueba de capacidad real | Plataforma |
