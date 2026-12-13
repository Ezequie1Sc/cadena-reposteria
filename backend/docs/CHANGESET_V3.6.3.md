# Inventario de la candidata

Base 3.6.2 en main, HEAD 687c02748d18b198537c3b1754d173aaa31e8c0d. Sin cambios rastreados previos. Respaldos ZIP e informes JUnit antiguos sin rastrear permanecen fuera del paquete. No se eliminaron archivos ni se modificaron dependencias, credenciales, perfiles remotos o historial Git.

Respaldo de los 360 archivos rastreados en .dg-recovery/source363.zip, manifiesto source363.sha256, SHA-256 07e9519c9195d92bb78e31440257aa43c30e7a55b1d480c13b63e0e760abc939. Las siete guías raíz editadas estaban ignoradas y no integraban ese inventario. Su texto previo se reconstruyó por separado en .dg-recovery/root-guides-before363-text.zip sin garantizar los bytes de fin de línea originales. Se ajustaron excepciones de Git para que sean revisables.

## Modificados frente al manifiesto inicial

- `.gitignore`
- `app/main.py`
- `app/modules/mobile/model.py`
- `app/modules/payments/checkout.py`
- `app/modules/payments/native_routes.py`
- `docs/MERCADO_PAGO_RECOVERY_GUIDE.md`
- `docs/NATIVE_CARD_PAYMENT_GUIDE.md`
- `docs/SAVED_CARDS_API_GUIDE.md`
- `docs/openapi.json`
- `tests/administracion/test_instalacion32.py`
- `tests/administracion/test_migracion33.py`
- `tests/administracion/test_pos_migrado.py`
- `tests/administracion/test_upgrade31.py`
- `tests/commercial/test_native_orders.py`
- `tests/integration/test_commerce_concurrency.py`
- `tests/test_native_capabilities.py`

## Guías preexistentes actualizadas fuera del inventario inicial

- `API_CONTRACT.md`
- `DATABASE_SCHEMA.md`
- `FLUTTER_INTEGRATION_GUIDE.md`
- `MIGRATION_GUIDE.md`
- `README.md`
- `SECURITY_REPORT.md`
- `TEST_REPORT.md`

## Creados para la entrega

- `alembic/versions/d36000300001_financial_keys.py`
- `app/modules/payments/financial_keys.py`
- `docs/CHANGESET_V3.6.3.md`
- `docs/DulceGestion-Backend-V3.6.3-OpenAPI.json`
- `docs/FINAL_ACCEPTANCE_MATRIX_V3.6.3.md`
- `docs/FINAL_ARCHITECTURE_REVIEW_V3.6.3.md`
- `docs/FINAL_HANDOVER_V3.6.3.md`
- `docs/FINAL_RELEASE_CHECKLIST_V3.6.3.md`
- `docs/FINANCIAL_RECOVERY_ARCHITECTURE_V3.6.3.md`
- `docs/FINANCIAL_RECOVERY_CONTRACT_V3.6.3.md`
- `docs/FINANCIAL_RECOVERY_RUNBOOK_V3.6.3.md`
- `docs/MOBILE_INTEGRATION_V3.6.3.md`
- `docs/RELEASE_CERTIFICATION_V3.6.3.md`
- `docs/RELEASE_NOTES_V3.6.3.md`
- `docs/SECURITY_REMEDIATION_V3.6.3.md`
- `docs/TEST_REPORT_V3.6.3-baseline-junit.xml`
- `docs/TEST_REPORT_V3.6.3-junit.xml`
- `docs/TEST_REPORT_V3.6.3-targeted-junit.xml`
- `docs/TEST_REPORT_V3.6.3.md`
- `scripts/verify_release_363.py`
- `tests/administracion/test_financial_resolution.py`

## Documentación raíz adicional preexistente incluida sin edición

- `ANGULAR_INTEGRATION_GUIDE.md`
- `BACKEND_GAPS.md`
- `COVERAGE_MATRIX.md`
- `DELIVERY_GUIDE.md`
- `FILE_INVENTORY.md`
- `IMPLEMENTATION_REPORT.md`
- `PERFORMANCE_REPORT.md`
- `POS_GUIDE.md`

El manifiesto externo .files.sha256 cubre la totalidad del ZIP. La migración añade gestion_interna.claves_mp. El contrato incorpora tres rutas y un encabezado CORS. Las pruebas existentes actualizan el head esperado y los conteos OpenAPI. Los nuevos casos se describen en el informe de pruebas.
