# Revisión de arquitectura · Alcance y límites

| Área | Evidencia local | Seguimiento |
|---|---|---|
| Identidad | app/core/jwt.py valida tipo, sujeto, versión y vigencia. sessions.rotate toma lock y revoca por reutilización. google.py valida audiencia y contempla nonce | Verificar configuración efectiva de nonce, clientes OAuth y claves por entorno con el propietario |
| Permisos | ClientUser y own_customer más validación de pedido. Pruebas de seguridad, sucursales y administración | Verificar roles reales y evitar accesos directos al esquema privado |
| API | CORS incorpora X-Financial-Context. DEBUG restringido y documentación desactivada en staging/production. NativeBodyLimit limita datos de creación. Errores financieros genéricos | Revisar política de logs del proxy y límites de infraestructura |
| Datos e imágenes | SQL parametrizado en cambios. Carga de imágenes limitada a 5 MiB y validación de contenido. Pool configurable y parámetros ocultos | Sin pruebas de carga remotas, almacenamiento ni garantías sobre todos los uploads |
| Comercio | Se conserva el flujo de cotización, reserva, venta, POS, SPEI y contra entrega. Pago y aplicación de evento verifican fase, sucursal y titular | Cotejar tiempos de expiración y conciliación en Staging |
| Integraciones | Checkout Pro separado de Checkout API. HMAC, consulta autorizada, validación de identidad e idempotencia por versión | Verificar en Sandbox los contratos reales, tiempos, disputas y devoluciones |
| Rendimiento | Dos índices únicos para exclusión de clave y huella. La consulta de historial se restringe por venta. La búsqueda histórica por clave aislada puede recorrer índices compuestos | Medir EXPLAIN con cardinalidad representativa antes de crear índices adicionales. La comprobación remota de tarjeta puede mantener lock de cartera |

La decisión compartida reside en financial_keys.py, los modelos en mobile/model.py y las transacciones en checkout.py y native_routes.py. El alta mantiene varias confirmaciones porque hay llamadas externas entre ellas. No se introdujeron colas ni cambios de infraestructura. La inspección transversal se apoyó en código y regresiones. No se realizó una auditoría manual exhaustiva de cada ruta, análisis completo de N+1, prueba de carga, certificación PCI DSS ni auditoría independiente.
