# DulceGestión Backend V3.5.0 — preparación de publicación

**GO para revisión del código. NO-GO para un despliegue automático en producción.** Antes del merge, verificar el servicio vinculado en Render, el respaldo restaurable, el orden de migración y los dos recorridos externos en staging. La validación de contratos entre clientes y servidor es estática. Las pruebas de backend usan claves sintéticas y transporte HTTP simulado para los proveedores.

## Git y respaldo

La rama local feat/backend-v3.5-auth-payments parte de b7f6ec97f05e50bcc09f7f83fe55da1078d8e364. La referencia pública main de github.com/Ezequie1Sc/cadena-reposteria coincide con origin/main local en 7a9661c1d0f142b50a9ac716d3066886849667b8. La rama está 0 por delante y 38 commits por detrás. El diff entre ambos commits en backend está vacío. En esta comparación no hay cambios remotos de backend que se superpongan con el parche. Revalidar main al publicar. Sparse checkout selecciona backend; el índice registra 279 entradas presentes y 137 con skip-worktree. Las comparaciones de ramas usaron objetos Git, incluidos los del frontend.

Inventario inicial: 19 archivos modificados y 13 nuevos. Se copiaron los contenidos completos de los 32 a `.dg-recovery/release35-290cc3c56ad74f8299cd643d0d1ca9a6.zip`. Se cotejó cada entrada con su original mediante SHA-256. SHA-256 del ZIP: `58C6218E45197361E6DB326EDA5187B1C72E199674244BF621B956AD4DF69104`. Para recuperar, extraer a una carpeta vacía y comparar antes de reponer archivos. El ZIP y .env están ignorados. .env carece de entrada en el índice. El único archivo de entorno candidato es .env.example. La inspección por patrones de claves privadas, tokens habituales y JWT completos en los 32 archivos no encontró coincidencias. Este control cubre los patrones consultados. git diff --check pasó.

## Contratos de Angular y Flutter

### Evidencia de ejecución — 9 de diciembre de 2026

| Comprobación | Resultado |
|---|---|
| Suite completa con PostgreSQL 18 efímero en loopback, fixtures SQLite y RUN_POSTGRES_INTEGRATION_TESTS=1 | 1.780 aprobadas, 0 fallidas, 0 omitidas en 251,82 s. Código de salida 0. Clúster detenido. Evidencia JUnit local en .dg-recovery/readiness-v35-results.xml |
| Migraciones | Head único d35000100001, revisión anterior d34000100001. La suite cubrió instalación, upgrade, downgrade y conservación de historial en PostgreSQL |
| Dependencias | python -m pip check pasó. OSV devolvió cero avisos conocidos en una consulta completa de 57 versiones fijadas entre producción y pruebas, incluidas certifi 2026.10.18 y opentelemetry-api 1.45.2 |
| Desafío Google | Prueba adicional en SQLite de la vigencia de 300 segundos y rechazo HTTP 401 al vencer |
| Alcance de la evidencia | Sin porcentaje de cobertura medido. Los resultados con proveedores simulados no acreditan disponibilidad, configuración de cuenta ni un recorrido real en Android |

| Comparación | Resultado |
|---|---|
| OpenAPI público V3.4 en Render | 124 rutas |
| V3.5 exportado con configuración de pruebas | 122 rutas; JSON idéntico al generado por app.openapi() |
| V3.5 con ADMINISTRACION_HABILITADA=true | 130 rutas; conserva todas las operaciones de V3.4 y sus definiciones de operación, incluidos códigos HTTP y requisitos de seguridad |
| Cambios en esquemas compartidos | LoginRequest incorpora persistent_session opcional con valor predeterminado false. TokenResponse amplía la respuesta con refresh_token y session_id opcionales. CheckoutResponse documenta checkout_url. Ningún esquema anterior desaparece con administración activa |

Las seis rutas nuevas son POST /auth/google/challenge, POST /auth/google, POST /auth/google/link, POST /auth/refresh, GET /auth/sessions y DELETE /auth/sessions/{session_id}. Las ocho rutas condicionadas por administración corresponden a beneficios (colección y detalle), identidad, alta de productos, alta con imagen, carga y eliminación de imágenes y movimiento de inventario operativo. Suponen diez operaciones HTTP. La diferencia de 124 a 122 se explica por seis altas y ocho rutas administrativas ausentes en el perfil de exportación. Mantener la bandera activa para Angular y generar su cliente desde el contrato del mismo perfil.

Angular V4.4.0 en origin/main consume /auth/login, access_token, token_type y, en el login por identificador, perfil. El contrato conserva esos campos y el JWT anterior sigue siendo válido hasta su expiración si se mantienen clave, algoritmo, estado de usuario, permisos y session_version. Las rutas POS, inventario, pedidos, ventas, tickets y carga WebP se conservan con administración activa. La suite del backend cubre esas operaciones. No se ejecutó Angular en navegador.

Se inspeccionó Flutter V3.1.1+7 en el directorio local llamado V3.1.0. El proveedor Flutter abre la vinculación exclusivamente ante 409 y el detalle literal **Ya existe un usuario con este correo electrónico**. Coincide con la validación actual del backend. Un 409 genérico de integridad se maneja como otro conflicto. El cliente comprueba correo y sujeto, solicita un segundo nonce distinto y obtiene una credencial nueva. Android usa setNonce. Flutter solicita sesiones persistentes, extrae session_id y refresh_token y lee checkout_url; el código nativo abre Custom Tabs. Las 124 pruebas móviles y el APK son evidencia aportada por el solicitante, no una ejecución de esta auditoría.

## Identidad, sesiones y pagos

El nonce se genera con aleatoriedad criptográfica, se guarda por digest, vence a los cinco minutos y se consume mediante DELETE condicional en la transacción de autenticación. Un 409 con rollback deja disponible el desafío original hasta que expire; la API garantiza un único uso exitoso. Flutter pide otro desafío para vincular. Google verifica firma RS256 con JWKS fijo, vigencia, emisor, audiencia autorizada, azp cuando difiere, sub y correo verificado. La vinculación comprueba Bearer y contraseña actual. Nuevas cuentas reciben rol cliente. Usuarios o clientes inactivos son rechazados en el flujo federado.

El refresh es opaco, con 48 bytes de entropía y digest SHA-256 en almacenamiento. La rotación bloquea la familia en PostgreSQL y conserva el digest consumido para detectar reutilización. Dos renovaciones simultáneas pueden producir una respuesta exitosa seguida de revocación por reuso. Flutter debe serializar las renovaciones. La expiración es absoluta; la revocación individual se comprueba también para JWT con sid. El logout global y los cambios que incrementan session_version invalidan credenciales anteriores. La suite cubre rotación, concurrencia, logout y acceso por rol.

Checkout Pro crea una order alojada con referencia persistida, clave de idempotencia, importes del servidor y endpoint oficial /v1/orders. El flujo histórico recupera preferencias mediante init_point. El cliente abre checkout_url del backend. La lista de pagos manuales no incluye Mercado Pago. La cotización y la apertura distinguen método inactivo/configuración deshabilitada. Se valida HTTPS y host permitido. El mismo endpoint de Orders sirve la integración de prueba y la real con las credenciales de la cuenta correspondiente. La lista local de dominios permite www.mercadopago.com.mx y www.mercadopago.com; confirmar el enlace efectivamente emitido por el vendedor de pruebas antes de cualquier ampliación. Los retornos configurados son URLs HTTPS del comercio. El webhook valida HMAC, consulta al proveedor y contrasta vendedor, moneda, importe y referencia. Una redirección, timeout o creación de order deja pendiente la confirmación. Hay pruebas de reintento, conciliación concurrente, venta y ticket únicos y stock. Conservar el trabajo periódico `python -m scripts.expire_mobile_reservations --limit 100` para liberar reservas vencidas. La bandera observada en pruebas locales fue false fuera de fixtures. El valor privado efectivo de Render queda por confirmar.

## Render y Supabase

El repositorio inspeccionado no contiene Blueprint render.yaml, Procfile ni pin de Python que certifique la configuración del Dashboard. El punto de entrada del proyecto es app.main:app. Configuración propuesta desde Root Directory `backend`: Build `python -m pip install -r requirements.txt`; Start `python -m uvicorn app.main:app --host 0.0.0.0 --port "$PORT"`; runtime de referencia Python 3.12.10; health check público GET /health. GET /health/database requiere Bearer administrador y ejecuta SELECT 1. Contrastar rama vinculada, root, filtros de build, runtime y Auto-Deploy en el Dashboard antes de autorizar el merge. Un merge a la rama vinculada puede iniciar el despliegue por commit o tras aprobar CI. Si se requiere una ventana manual, coordinar Auto-Deploy Off antes de fusionar. [Documentación de Render](https://render.com/docs/deploys)

| Configuración | Acción para el operador |
|---|---|
| APP_ENV, DEBUG, DATABASE_URL, MIGRATION_DATABASE_URL | production, debug apagado, conexión de aplicación y conexión separada para DDL. Alembic usa DATABASE_URL como alternativa cuando falta MIGRATION_DATABASE_URL. Verificar destino explícitamente |
| JWT_SECRET_KEY, JWT_ALGORITHM, JWT_ACCESS_TOKEN_EXPIRE_MINUTES | Preservar valores existentes para los clientes anteriores |
| GOOGLE_CLIENT_IDS, GOOGLE_PRESENTER_IDS, GOOGLE_REQUIRE_NONCE, REFRESH_TOKEN_DAYS | Listas JSON de audiencias web y presentadores Android del ambiente. Exigir nonce. Refresh predeterminado de 30 días |
| MERCADO_PAGO_ENABLED, MERCADO_PAGO_ACCESS_TOKEN, MERCADO_PAGO_WEBHOOK_SECRET, MERCADO_PAGO_COLLECTOR_ID, MERCADO_PAGO_APPLICATION_ID | Identidad del vendedor y aplicación del mismo ambiente. Habilitar únicamente después del ensayo autorizado |
| MERCADO_PAGO_NOTIFICATION_URL, MERCADO_PAGO_SUCCESS_URL, MERCADO_PAGO_PENDING_URL, MERCADO_PAGO_FAILURE_URL | Webhook público y retornos HTTPS revisados por ambiente |
| ADMINISTRACION_HABILITADA, CORS_ORIGINS, DOCS_ENABLED | Mantener paridad administrativa con V3.4, orígenes Angular explícitos y política de visibilidad de Swagger |
| Pool, inventario, imágenes, correo, Supabase Storage y rutas | Conservar las variables preexistentes de app/core/config.py y .env.example; prestar atención a DB_TRANSACTION_POOLER, RESERVA_MINUTOS, QUOTE_MINUTES y los parámetros WebP |

1. Antes de tocar producción, verificar un respaldo restaurable de Supabase, hora de corte y procedimiento de restauración aislada. Registrar revisión de esquema y commit desplegado de Render. Ensayar primero con staging, claves y comprador de prueba.
2. En un job único, desde backend y con las variables del ambiente autorizado, ejecutar `python -m alembic current` y `python -m alembic heads`. Exigir revisión aplicada d34000100001 y head del código d35000100001. Detenerse ante divergencias.
3. Con aprobación de producción, ejecutar `python -m alembic upgrade d35000100001` y repetir `python -m alembic current`. Verificar las tablas gestion_interna.identidades_google, desafios_google, sesiones_usuario y tokens_renovacion. Revisar FK, unicidad por sub y usuario, índices por usuario/sesión/vencimiento y privilegios del rol runtime. Confirmar que PostgREST no expone gestion_interna y que PUBLIC, anon y authenticated carecen de acceso. El DDL es aditivo y permite mantener V3.4 atendiendo durante la transición.
4. Desplegar exactamente el commit revisado después del paso anterior. Verificar /health, health/database con administrador, versión del OpenAPI y 130 rutas bajo el mismo perfil. Probar login tradicional y JWT previamente emitido. En staging probar POS, WebP, registro Google en dispositivo, 409 y vinculación, refresh concurrente y checkout de prueba con webhook y ticket. Supervisar 401, 409, 429, 503, inventario y conciliaciones pendientes.
5. Ante regresión, detener la promoción y volver al commit V3.4 anterior en Render conservando las tablas y los secretos. V3.4 desconoce sid y por sí solo no aplica revocaciones individuales de V3.5 a JWT aún vigentes. Antes de retroceder tras tráfico real, evaluar esa ventana, restringir tráfico de autenticación y coordinar invalidación global autorizada o esperar la expiración de los access tokens. Para downgrade de esquema, solo con respaldo y autorización, verificar que no existen identidades ni sesiones; la migración rechaza su eliminación si contienen datos. En un entorno desechable el comando es `python -m alembic downgrade d34000100001`. Evitar restaurar un respaldo por encima de ventas posteriores.

## Publicación propuesta

Desde backend. Los siguientes comandos son material para revisión humana y requieren autorización futura. El commit de autenticación contiene el código y su migración juntos para que una revisión desplegable incluya sus tablas.

```powershell
git add -- app/modules/payments/checkout.py app/modules/payments/checkout_routes.py app/modules/payments/mercado_pago.py tests/commercial/test_checkout_pro.py
git commit -m "fix(payments): validate Checkout Pro recovery and redirect responses"
git add -- .env.example app/api/routes/auth.py app/core/auth.py app/core/config.py app/core/jwt.py app/core/login.py app/core/rate_limit.py app/modules/auth/google.py app/modules/auth/sessions.py alembic/versions/d35000100001_google_sessions.py tests/administracion/test_instalacion32.py tests/administracion/test_migracion33.py tests/administracion/test_pos_migrado.py tests/administracion/test_upgrade31.py tests/administracion/test_sesiones35.py tests/security/test_auth_v35.py tests/security/test_http_security.py
git diff --cached --check
git commit -m "feat(auth): add federated customer identity and rotating sessions"
git add -- requirements.txt
git commit -m "fix(deps): update certifi and OpenTelemetry security fixes"
git add -- app/main.py docs/.gitignore docs/BACKEND_V3.5_RELEASE_NOTES.md docs/DATABASE_MIGRATION_V3.5.md docs/GOOGLE_AUTH_SETUP.md docs/MERCADO_PAGO_CHECKOUT_GUIDE.md docs/MOBILE_API_INTEGRATION_V3.5.md docs/SECURITY_VALIDATION_V3.5.md docs/TEST_REPORT_V3.5.md docs/DulceGestion-Backend-V3.5.0-OpenAPI.json
git add -- docs/RELEASE_READINESS_V3.5.0.md
git diff --cached --check
git commit -m "docs(release): prepare backend 3.5.0 contract and rollout"
git diff --name-status origin/main...HEAD
git push -u origin feat/backend-v3.5-auth-payments
```

**Título del PR:** Backend V3.5.0 — autenticación Google, sesiones rotatorias y preparación de Checkout Pro.

**Descripción propuesta:** Incorpora autenticación federada de clientes con vinculación explícita, rotación y revocación de sesiones por dispositivo, y controles para respuestas de Checkout Pro. Mantiene el login tradicional de Angular y documenta el contrato móvil. Requiere aplicar d35000100001 antes de desplegar el código. Preservar el perfil administrativo, validar las credenciales y los recorridos externos en staging y coordinar el auto-deploy antes del merge. El rollback recomendado conserva las tablas nuevas y requiere considerar los JWT con sid ya emitidos.
