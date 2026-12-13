# DulceGestión · Entrega 3.6.3

Propietario y autor del proyecto — Orlando Ezequiel Salazar Cruz.

1. Leer [dictamen](RELEASE_CERTIFICATION_V3.6.3.md), [aceptación](FINAL_ACCEPTANCE_MATRIX_V3.6.3.md) y [evidencia](TEST_REPORT_V3.6.3.md).
2. Revisar [inventario](CHANGESET_V3.6.3.md), [arquitectura](FINAL_ARCHITECTURE_REVIEW_V3.6.3.md) y [seguridad](SECURITY_REMEDIATION_V3.6.3.md).
3. Entregar al equipo móvil [contrato](FINANCIAL_RECOVERY_CONTRACT_V3.6.3.md), [matriz móvil](MOBILE_INTEGRATION_V3.6.3.md) y [OpenAPI](DulceGestion-Backend-V3.6.3-OpenAPI.json).
4. Coordinar [protocolo](FINANCIAL_RECOVERY_ARCHITECTURE_V3.6.3.md), [incidentes](FINANCIAL_RECOVERY_RUNBOOK_V3.6.3.md) y [migración y rollback](FINAL_RELEASE_CHECKLIST_V3.6.3.md).

## Integridad

El ZIP se acompaña de un manifiesto SHA-256 por archivo y hash del contenedor. Comprobar con Get-FileHash -Algorithm SHA256 y contrastar cada entrada con el manifiesto externo. El paquete se forma con archivos rastreados de código, pruebas, recursos de correo, documentación, scripts y configuración de ejemplo más las altas explícitas del changeset. Los informes XML se entregan sin nombre del host. El respaldo fuente local y los XML brutos se conservan fuera del ZIP.

El filtro de patrones examina exclusivamente el inventario seleccionado como bytes. Busca cabeceras de clave privada RSA, EC, OpenSSH o genérica, identificadores AKIA de 20 caracteres, APP_USR seguido de al menos diez dígitos y sufijo largo, y JWT con cabecera y cuerpo eyJ y firma larga. Ante coincidencia detener y registrar solo ruta y categoría. Repetir con la herramienta local de verificación del paquete. El filtro no cubre formatos desconocidos ni prueba ausencia de secretos. Las pruebas contienen ejemplos sintéticos.
