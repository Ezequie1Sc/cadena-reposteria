# Lista de liberación · Procedimiento pendiente

Ningún paso remoto se ejecutó. El propietario es Orlando Ezequiel Salazar Cruz.

1. Someter ZIP y SHA-256 a auditoría independiente. Revisar [cambios](CHANGESET_V3.6.3.md), pruebas y hallazgos. Exigir autorización para compartir archivos fuera del equipo.
2. Con autorización del propietario preparar rama sobre el HEAD auditado. Revisar guías antes ignoradas y excluir evidencias locales ajenas. Solicitar autorización explícita para add y commits atómicos de migración, flujo y pruebas, contrato y documentación. Push solo a rama autorizada y PR con permiso propio. Revisión humana obligatoria para esta propuesta de entrega. Merge o rebase requieren permisos independientes.
3. Antes de Staging, obtener aprobación independiente para respaldo, acceso de DBA y prueba de restauración. Inventariar perfiles y escritores, comprobar head d36000200001, espacio, privilegios y ausencia de divergencia. Suspender escrituras nativas y drenar procesos antiguos. Conservar Checkout Pro separado.
4. Con autorización de migración y revisión del SQL, ejecutar `python -m alembic upgrade d36000300001` con conexión de migración de Staging verificada por el responsable. Crea tabla vacía con dos índices únicos y FK a usuarios y pedidos. Las FK requieren locks sobre tablas referenciadas. Planificar ventana, timeout de locks y rollback transaccional ante conflicto. Verificar versión, RLS, ausencia de privilegios públicos y capacidad de lectura e inserción del backend sin conceder permisos a los clientes.
5. Autorizar por separado despliegue de Staging. Sustituir todos los escritores, verificar GET /health y GET /health/database como administrador, autenticación, CORS, rutas, capacidades QA y denegación fuera de lista. Docs y DEBUG desactivados. No abrir resoluciones mientras persista un escritor antiguo.
6. Autorizar regresión remota no transaccional y posterior integración de Flutter 3.2.4+13. Requiere validación física, firma Release, segregación de ambientes y diario persistente. Autorizar de forma independiente homologación Sandbox y ensayos de respuestas perdidas y webhooks. Registrar evidencias redactadas.
7. Evaluar Production en comité con propietario, seguridad, finanzas y DBA. Exigir aprobación de migración y despliegue por separado. Mantener pagos nativos reales bloqueados hasta homologación y permiso adicional explícito.

## Rollback

Detener nuevas altas y pagos nativos, mantener consultas y conciliación con un escritor compatible. Si la tabla está vacía, testar primero en réplica aislada `python -m alembic downgrade d36000200001`. El downgrade adquiere ACCESS EXCLUSIVE y aborta ante cualquier fila. Si hay decisiones conservar tabla, historial y versión compatible. No volver a 3.6.2 con escrituras habilitadas ni restaurar una copia anterior sin reconciliar todas las decisiones posteriores. El propietario debe autorizar toda intervención remota.
