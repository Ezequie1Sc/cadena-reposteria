Render Free · Barrera temporal de Backend V3.6.5
=================================================

Aplicable únicamente a dulcegestion-staging-v365. Mantener suspendido el
servicio anterior. El 403 del panel ocurrió antes del build. Los comandos
cortos reducen el texto enviado y simplifican la revisión. El origen del
403 sigue sin confirmación.

Configuración tras la revisión y publicación autorizada
-------------------------------------------------------

Seleccionar Python 3, rama main, raíz backend/, Auto-Deploy y PR Previews
desactivados, Health Check Path /health, Pre-Deploy vacío. No vincular
credenciales, grupos, tareas ni archivos secretos. Usar el SHA completo
del commit aprobado que ya contenga estos scripts en main. Obtenerlo de
GitHub y confirmar el contenido del commit antes de fijarlo en Render.
No usar el SHA de V3.6.5 anterior a los scripts ni una expresión dinámica.

Build Command::

    test "$RENDER_GIT_COMMIT" = "${DG_EXPECTED_SHA:?}" && python -IB scripts/render_maintenance.py build && python -m pip install -r requirements.txt

Start Command::

    test "$RENDER_GIT_COMMIT" = "${DG_EXPECTED_SHA:?}" && python -IB scripts/render_maintenance.py start

Variables del servicio, sustituyendo el marcador de SHA::

    PYTHON_VERSION=3.12.10
    APP_ENV=staging
    DG_MAINTENANCE=locked
    WEB_CONCURRENCY=1
    DG_EXPECTED_SHA=<SHA aprobado de 40 caracteres hexadecimales en minúsculas>
    DG_GUARD_SHA256=4247e11aff66371fe3e5302e5e45fc4320f82081c8c2e67f852bbd3af9bd374d

Render proporciona PORT y RENDER_*. No sobrescribirlos. El control POSIX
precede a la ejecución de Python. El guard comprueba de nuevo el SHA, la
rama, servicio, configuración y huellas en ambas fases. El hash original
9b6c68b0b8fa2b92211025ac73a5317f3d1d4565230368684f2494490b65bd03
cubre app/ y requirements.txt sin cambios. Los dos scripts operativos se
verifican con la huella externa independiente. La entrada de cada archivo
es ruta POSIX relativa, dos puntos y digest SHA-256 binario del contenido,
en orden lexicográfico y con CRLF normalizado a LF en .py y .txt.
Cualquier cambio requiere revisión y nueva validación antes de actualizar
los valores. Ante un error, detenerse. No eliminar comprobaciones.

Validación
----------

Con Python 3.12.10 y dependencias presentes desde backend/::

    python -IB scripts/verify_render_maintenance.py

La prueba simula los metadatos de Render y utiliza una copia aislada.
50 comprobaciones locales con Windows y pruebas de sintaxis y controles
de SHA en Git Bash POSIX con LF. Sin instalación ni despliegue. La
ejecución en Linux nativo y la aceptación del panel siguen pendientes.

Solo GET /health sin query debe devolver 200 con mode maintenance.
El resto de solicitudes HTTP válidas que llegan al servidor recibe 503.
El proceso público no monta el backend. Se comprueba su importación en
un hijo con configuración sintética, sin lifespan. Los controles de
importación no sustituyen a un firewall. El build necesita acceso a los
paquetes. La barrera no se utiliza para conectar a Staging.

Si persiste el 403, registrar hora UTC, estado del POST y del preflight
si existe, identificador de petición y mensaje redactado para soporte de
Render. No compartir cookies, tokens, cuerpos privados ni HAR sin filtrar.
Comprobar permisos del workspace, sesión y estado del servicio antes de
reintentar. No intentar crear duplicados.
