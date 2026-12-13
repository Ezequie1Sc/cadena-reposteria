> Para la candidata 3.6.3 consultar [la guía vigente](docs/FINAL_RELEASE_CHECKLIST_V3.6.3.md). El contenido anterior se conserva como referencia histórica.

# Instalación y migración a V3.2

La cadena es `ca41d72b8610 → f321b0042201 → d31000100001 → d32000100001`. Alembic aplica solo las revisiones pendientes. Los archivos de versiones publicados se conservan. Las instrucciones siguientes se ejecutan desde backend en PowerShell.

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\python -m pip install -r requirements-dev.txt
Copy-Item .env.example .env
.\.venv\Scripts\python -m pip check
```

Configura DATABASE_URL con la conexión de la aplicación y MIGRATION_DATABASE_URL con la de DDL si son distintas. Para una instalación nueva genera una clave JWT local con `python -c "import secrets; print(secrets.token_urlsafe(48))"`. Para una migración conserva la clave anterior, que también protege los códigos presenciales pendientes.

## Instalación local vacía

Crea en pgAdmin una base vacía de desarrollo con propietario local. Verifica el nombre en DATABASE_URL. Desde backend ejecuta:

```powershell
.\.venv\Scripts\python -m scripts.init_local
.\.venv\Scripts\python -m scripts.bootstrap_admin
.\.venv\Scripts\python -m alembic current
.\.venv\Scripts\python -m uvicorn app.main:app --reload
```

El instalador solo admite loopback y comprueba que los esquemas de destino estén vacíos. En una transacción materializa el esquema base distribuido, crea el catálogo de roles y ejecuta las migraciones históricas hasta head. Inicializa EFECTIVO, TARJETA y SPEI. La cuenta inicial se crea mediante el asistente interactivo. Una base nueva requiere que el administrador configure sucursales, categorías, personal y existencias.

## Instalación histórica

1. Detén escrituras en el entorno de ensayo y restaura un respaldo Custom de pgAdmin en otra base. Conserva el código anterior y la configuración de la instalación. Revisa `SELECT current_database(), current_user, inet_server_addr();`.
2. Ejecuta `python -m alembic current`, `python -m alembic heads`, `python -m alembic upgrade d32000100001` y de nuevo `python -m alembic current` con el intérprete del entorno. El inicializador de base vacía corresponde únicamente a instalaciones nuevas.
3. La migración materializa los tres permisos que V3.1 concedía a un empleado sin fila de acceso. Respeta las filas explícitas y conserva el reparto como permiso independiente. Revisa con administración las cuentas antiguas cuyo puesto actual ya no justifique esos permisos. Las altas nuevas sin permisos comienzan con un conjunto vacío.
4. En el clon, coteja usuarios y versiones de sesión, totales y cantidades de ventas, inventario, pagos, tickets, pedidos e historial contra el respaldo. Verifica un login histórico y una activación pendiente. Si faltan métodos de pago en una instalación existente, `python -m scripts.init_payment_methods` inserta solo los códigos ausentes. Esta acción comercial es independiente de la migración.
5. En caso de reversión restaura el respaldo en otra base y valida operaciones posteriores antes de cambiar conexiones. Los eventos de sistema creados en V3.2 admiten usuario nulo y no pueden representarse fielmente en el esquema anterior.

## Pool de conexiones

DB_POOL_SIZE y DB_MAX_OVERFLOW valen 5 por defecto. Por proceso hay hasta 10 conexiones temporales con esos valores. Dimensiona todos los procesos y trabajos juntos. DB_POOL_TIMEOUT y DB_POOL_RECYCLE están en segundos. DB_TRANSACTION_POOLER=true desactiva la preparación automática de sentencias de Psycopg para conectarse mediante un pool transaccional. Usa conexión directa o de sesión para migrar. Valida con el plan real de Supabase antes de publicar.
