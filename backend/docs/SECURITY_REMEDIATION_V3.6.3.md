# Seguridad · Registro de hallazgos

| Nivel | Hallazgo | Tratamiento |
|---|---|---|
| Alto | REC-01. Journal sin POST y posible llegada tardía | Registro único y cierre serializado. Verificado localmente para referencias nuevas. Integración y operación pendientes |
| Alto | Escritor 3.6.2 o restauración anterior al cierre podría ignorar la exclusión | Bloquear despliegue mixto y rollback a escritores antiguos. Verificar continuidad de base antes de habilitar |
| Medio | El contrato genérico indicaba 3.6.0 | Regeneración y prueba de igualdad de ambas copias |
| Medio | Token presentado en una operación nueva tras uso anterior | Huella única por vendedor y ambiente en las nuevas admisiones. Los tokens previos al upgrade quedan fuera |
| Medio | SDK-01 y MP-ENV-01 | Pendientes en Android. El backend no inspecciona los metadatos internos del SDK |
| Bajo | Ruta del intérprete virtual inaccesible y caché local sin permisos | Se usó Python compatible y caché aislada sin cambiar instalaciones |
| Informativo | Cobertura local limitada | Sin auditoría de avisos en línea ni confirmación de privilegios remotos |

No se identificó un crítico confirmado en el alcance revisado. La revisión no garantiza ausencia de vulnerabilidades. Persisten controles de capacidad, perfil y titularidad. El token se recibe como SecretStr y la resolución no requiere cuerpo. Mantener redactados headers, consultas y errores en cualquier proxy o sistema de observabilidad.

El rol de ejecución debe tener únicamente los accesos requeridos para SELECT e INSERT de claves. Verificar políticas efectivas en el destino. RLS está habilitada sin políticas públicas. El dueño y los roles con BYPASSRLS pueden omitirla. Los clientes directos anon/authenticated no deben tener acceso. Auditar además permisos heredados y privilegios por defecto antes de habilitar.
