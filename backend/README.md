# DulceGestión Backend 3.6.3 · Candidata para auditoría

Propietario y autor del proyecto — Orlando Ezequiel Salazar Cruz.

Consultar primero la [entrega 3.6.3](docs/FINAL_HANDOVER_V3.6.3.md), el [contrato móvil](docs/FINANCIAL_RECOVERY_CONTRACT_V3.6.3.md) y la [lista de liberación](docs/FINAL_RELEASE_CHECKLIST_V3.6.3.md). Requiere Alembic d36000300001 y continuidad del registro de claves. Pagos nativos reales en Production permanecen bloqueados. Las secciones de versiones anteriores documentan antecedentes.

FastAPI para administración, mostrador y comercio móvil. Python 3.12, SQLAlchemy, Alembic y PostgreSQL. La ruta de actualización desde V2 pasa por V3. Empieza por **MIGRATION_GUIDE.md** antes de iniciar una API nueva contra una base antigua.

| Para trabajar con | Documento |
|---|---|
| Alta presencial, caja y operación de pedidos | ANGULAR_INTEGRATION_GUIDE.md y POS_GUIDE.md |
| Clientes, domicilios, catálogo, checkout y seguimiento | FLUTTER_INTEGRATION_GUIDE.md |
| Cobertura, horarios, tarifas y cobros contra entrega | DELIVERY_GUIDE.md |
| Rutas y esquemas | API_CONTRACT.md y docs/openapi.json |
| Arquitectura, auditoría y archivos modificados | IMPLEMENTATION_REPORT.md y FILE_INVENTORY.md |
| Persistencia y migraciones | DATABASE_SCHEMA.md y MIGRATION_GUIDE.md |
| Verificación, seguridad y límites | TEST_REPORT.md, SECURITY_REPORT.md y BACKEND_GAPS.md |

Desde esta carpeta, con .env local configurado y una copia migrada de la base, ejecuta `python -m uvicorn app.main:app --reload`. Swagger está en /docs cuando DOCS_ENABLED=true. El script interactivo `python -m scripts.bootstrap_admin` sirve para instalaciones que aún carecen de administrador.

En una base PostgreSQL local vacía utiliza `python -m scripts.init_local` y después `python -m scripts.bootstrap_admin`. Para reproducir la validación en Windows consulta TEST_REPORT.md y ejecuta scripts/validate.ps1. CHANGELOG.md y PERFORMANCE_REPORT.md comparan los resultados con V3.1.
