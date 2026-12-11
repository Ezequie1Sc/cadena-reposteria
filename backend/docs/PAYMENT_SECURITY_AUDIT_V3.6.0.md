# Auditoría de pagos nativos

Los esquemas prohíben campos extra, reciben el token como SecretStr y devuelven un mensaje fijo para errores de validación financiera. Los modelos persistentes admiten referencias, cuatro dígitos y vencimiento. El diario de Orders nativo conserva el importe. Las instantáneas de respuesta del proveedor se reducen a atributos financieros verificados. El webhook valida HMAC antes de consultar el recurso oficial.

La aplicación nunca debe habilitar captura de cuerpos HTTP ni de cabeceras Authorization en proxies, OpenTelemetry o APM. El entorno de producción y los exportadores externos no fueron inspeccionados. La ausencia de PAN, CVV y tokens en la configuración real de infraestructura requiere verificación antes de habilitar. La tokenización no acredita cumplimiento PCI DSS.

Los identificadores de tarjeta SDK se entregan solo a su propietario. La autenticación adicional en Android, la asociación token-tarjeta en la respuesta real, la habilitación del vendedor y la aceptación externa siguen pendientes.

Los dos POST que reciben tokens exigen application/json y limitan la entrada a 4096 bytes, también en transferencias fragmentadas. El middleware usa memoria y rechaza multipart antes del procesamiento de archivos. El servidor responde 413 al superar el límite y 415 para otro tipo de contenido. La clave privada de firma del webhook nativo se configura por separado de Checkout Pro.

Se consultaron los metadatos públicos de PyPI para las 57 versiones fijadas en requirements.txt y requirements-dev.txt. Las 57 consultas respondieron y ninguna enumeró avisos de vulnerabilidad vigentes. Esta revisión cubre avisos publicados por PyPI para esos pines a la fecha de consulta.

## Evidencia local verificada

- 863 pruebas específicas de autenticación, pagos nativos, cartera, migraciones, concurrencia y seguridad pasaron sobre PostgreSQL 18.6 aislado.
- La suite completa local pasó 1,866 pruebas con 0 fallidas y 0 omitidas.
- `pip check` pasó sin dependencias incompatibles.
- El arranque Uvicorn en loopback respondió 200 en `/health`.
- Se exportó y comparó el contrato OpenAPI 3.1.0 con administración habilitada y deshabilitada.
- Perfil habilitado: 137 rutas y 178 operaciones HTTP.
- Perfil deshabilitado: 129 rutas y 168 operaciones HTTP.
- Todas las rutas, métodos HTTP y esquemas de V3.5.1 están presentes en el perfil habilitado de V3.6.0.
- `pip check` pasó sin dependencias incompatibles.
- `pip-audit` auditó los manifiestos `requirements.txt` y `requirements-dev.txt`: no encontró vulnerabilidades conocidas.
- El escaneo de patrones fuertes no encontró claves privadas, claves AWS ni valores secretos incrustados en código o documentación. Existe un `.env` local real excluido de Git y no fue modificado.
- Los secretos reales de producción no fueron modificados ni probados contra servicios externos.
- El registro de tarjetas, los pagos nativos y los webhooks externos permanecen deshabilitados por defecto. 3DS Android, credenciales reales y PostgREST de Supabase requieren aprobación externa.
