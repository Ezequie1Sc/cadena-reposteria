> Para la candidata 3.6.3 consultar [la guía vigente](docs/SECURITY_REMEDIATION_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Seguridad

- JWT y revocación proceden de V2. Login comprueba cuenta, rol y asignación vigentes. Cambiar contraseña, suspender, dar de baja o cambiar permisos invalida sesiones según session_version. El código se genera con aleatoriedad criptográfica, queda ligado a usuario y propósito por HMAC, vence y aplica límite de intentos. La comprobación y el consumo bloquean la fila. Solo la respuesta de emisión entrega el código. En producción usa TLS y mantén JWT_SECRET_KEY fuera del repositorio.
- Los clientes obtienen cliente_id del perfil autenticado. Cada lectura o escritura de domicilio, oferta, pedido y ticket verifica la propiedad. Un repartidor dedicado ve sus viajes asignados y el contacto necesario; su JWT no habilita caja, ventas, gestión de pedidos ni administración.
- Precios, existencias, portes y cambio se determinan en el servidor. Esquemas de entrada cerrados rechazan campos adicionales. Cotización, checkout y conciliación se ejecutan con límites de estado y transacciones. Los conflictos revierten los registros relacionados. Un pedido no admite una segunda cotización consumida ni una segunda conciliación. Las referencias SPEI móviles aprobadas son únicas.
- Las políticas se actualizan juntas bajo bloqueo de sucursal; los rangos deben cubrir [0,max_km] de forma continua. Las filas de dirección / cotización quedan en un esquema privado. La dirección histórica permanece accesible solo a su propietario y personal autorizado. El seguimiento de clientes devuelve eventos sin identificador ni datos de contacto del empleado.
- Los parámetros de usuario se enlazan mediante SQLAlchemy. La URL del proveedor es configuración del servidor; el cliente solo aporta coordenadas numéricas validadas. OSRM usa timeout y conexión directa sin proxies ambientales ni redirecciones. Revisa la política de registros de tu proveedor: éste recibe coordenadas.
- La seguridad PostgreSQL y Supabase incluye los REVOKE de las migraciones anteriores y la restricción de tablas privadas frente a PUBLIC, anon y authenticated. La revisión en una base local comprueba el esquema y los contratos. Las credenciales reales de producción y la configuración de su red no formaron parte de las pruebas.

## Riesgos operativos

Una referencia SPEI es evidencia para revisión humana; quien la confirma debe verificar el abono real. Un código o JWT se trata como secreto. Define retención de cotizaciones no consumidas, auditoría y datos de domicilio, plazos de respaldo y permisos del personal de soporte. Login y operaciones de credenciales reutilizan el rate limiting existente. El coste y las cuotas de enrutamiento requieren límites operativos adicionales al publicar la API.

## Controles modificados en V3.2

La autorización operativa se declara con dependencias por router y se completa en los servicios según la acción y el recurso. La autenticación conserva el contexto de empleado solo durante esa solicitud HTTP. En mutaciones se vuelve a comprobar versión y asignación bajo bloqueo. Las cajas ajenas quedan fuera de las consultas del empleado, incluso en su sucursal. El control del movimiento se ejecuta también cuando existe una respuesta idempotente previa.

Con credenciales de aplicación y después con la cuenta de migración, ejecuta `python -m scripts.check_db_security` en un clon. Compara propietario, BYPASSRLS, USAGE del esquema interno y privilegios efectivos en tablas y secuencias. El diagnóstico enumera anon y authenticated cuando existen. Una cuenta sin USAGE no puede resolver objetos en ese esquema. Para comprobar RLS por fila se requiere ensayar con el rol y las políticas reales de la instalación. Los ensayos con el propietario local verifican integridad y contratos SQL.
