# DulceGestión

DulceGestión es una plataforma de gestión comercial para una cadena de repostería. Cubre el catálogo, el inventario por sucursal, los pedidos, el punto de venta, los empleados y los pagos con Mercado Pago. Este monorepo reúne sus tres aplicaciones:

| Directorio | Aplicación | Tecnología |
|---|---|---|
| [`backend/`](backend/) | API REST | Python, FastAPI, SQLAlchemy, Alembic, PostgreSQL |
| [`frontend/`](frontend/) | Aplicación web: administración, empleados y tienda | Angular, TypeScript, pnpm |
| [`mobile/`](mobile/) | Aplicación móvil para clientes | Flutter, Dart (Android con flavors `staging` y `production`) |

Cada aplicación conserva su propia documentación detallada:

- [`backend/README.md`](backend/README.md)
- [`mobile/README.md`](mobile/README.md) y [`mobile/docs/`](mobile/docs/)

## Arquitectura

```text
 Navegador (Angular) ─┐
                      ├──► API FastAPI ──► PostgreSQL
 App móvil (Flutter) ─┘        │
                               └──► Mercado Pago (Checkout Pro y Checkout API / Orders)
                                       ▲
                       webhooks firmados (HMAC) ─┘
```

- **Backend.** Es la única fuente de verdad comercial y financiera: pedidos, reservas de inventario, ventas, pagos y tickets.
  - Los pagos usan idempotencia, conciliación con Mercado Pago y validación HMAC de los webhooks.
  - El esquema se versiona con Alembic.
- **Frontend.** Aplicación Angular que consume la API. La configuración de su despliegue está en `frontend/vercel.json`.
- **Móvil.**
  - Usa Riverpod, go_router y Dio. Los tokens viven en almacenamiento seguro.
  - Los pagos con tarjeta usan el formulario nativo del SDK de Mercado Pago.
  - Cada flavor solo arranca con su par autorizado de entorno y URL de API.

## Requisitos

| Aplicación | Herramientas |
|---|---|
| Backend | Python 3.12 y PostgreSQL |
| Frontend | Node.js y pnpm (versión indicada por `frontend/pnpm-lock.yaml`) |
| Móvil | Flutter estable con Dart 3.4 o superior, Android SDK y JDK |

## Desarrollo local

### Backend

```bash
cd backend
python -m venv .venv
# Windows: .venv\Scripts\activate    ·    Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt -r requirements-dev.txt
# Configura backend/.env a partir de la documentación del backend (nunca lo publiques)
python -m scripts.init_local          # base local vacía
python -m scripts.bootstrap_admin     # primer administrador
python -m uvicorn app.main:app --reload
```

### Frontend

```bash
cd frontend
pnpm install --frozen-lockfile
pnpm start            # ng serve
pnpm start:local      # contra la API local
```

### Móvil

```bash
cd mobile
flutter pub get
flutter run --flavor staging \
  --dart-define=APP_ENV=staging \
  --dart-define=API_BASE_URL=<URL de la API de staging>
```

`APP_ENV` y `API_BASE_URL` son obligatorios y deben coincidir con el flavor. Si no coinciden, la app muestra «Configuración inválida» y no arranca. Esta validación es intencional. Los comandos de compilación completos están en [`mobile/docs/BUILD_AND_INSTALLATION_V3.3.0.md`](mobile/docs/BUILD_AND_INSTALLATION_V3.3.0.md).

## Pruebas

| Aplicación | Comando | Notas |
|---|---|---|
| Backend | `cd backend && python -m pytest -q` | Las pruebas de integración con PostgreSQL requieren `RUN_POSTGRES_INTEGRATION_TESTS=1` y una base local dedicada en `TEST_DATABASE_URL`. |
| Frontend | `cd frontend && pnpm typecheck && pnpm build && pnpm test` | También existen `pnpm test:ui`, `pnpm test:payment-return` y `pnpm test:api`. La última levanta una API local temporal y requiere `DG_BACKEND_DIR` y `DG_PYTHON`. |
| Móvil | `cd mobile && flutter analyze && flutter test` | — |

## Entornos: Staging y producción

| | Staging | Producción |
|---|---|---|
| Propósito | Validación funcional y financiera con credenciales de prueba | Operación real |
| Mercado Pago | Credenciales **TEST** (Sandbox) | Credenciales productivas |
| App móvil | Flavor `staging`; pagos nativos habilitados solo aquí | Flavor `production` |
| Datos | Base de datos de staging independiente | Base de datos productiva |

Reglas:

- Las credenciales, las cadenas de conexión y los secretos de webhook viven **solo** en las variables de entorno de cada servicio de despliegue. Nunca se versionan: `.env`, `key.properties` y los keystores están excluidos por `.gitignore`.
- Ningún APK, AAB ni artefacto de compilación se publica en el repositorio.
- Un cambio llega a producción solo después de validarse en Staging.

**Estado actual:** el flujo de pago nativo con tarjeta nueva y la recuperación de pagos rechazados están validados en Staging. La autenticación bancaria 3DS y la habilitación en producción siguen pendientes de una validación independiente.

## Flujo de contribución

- **Ramas:** se trabaja en ramas temáticas (`feat/…`, `fix/…`, `chore/…`) que se integran a `main` mediante Pull Request.
- **Integración:** con *merge commit*; no se usan squash, rebase ni force push sobre `main`.
- **Commits:** firmados, con autoría real y sin atribuciones automáticas.
- **Mensajes:** siguen Conventional Commits.
