# Aislamiento Android

| Variante | Paquete | Etiqueta | APP_ENV | Origen exacto |
|---|---|---|---|---|
| staging | com.dulcegestion.mobile.staging | DulceGestión QA | staging | https://dulcegestion-staging.onrender.com |
| production | com.dulcegestion.mobile | DulceGestión | production | https://cadena-reposteria.onrender.com |

El bootstrap lee getEnvironmentInfo antes de preferencias, providers y restauración. Compara paquete instalado, APPLICATION_ID, FLAVOR, FLAVOR_ENV, AUTHORIZED_API_URL y ambos defines. Si el canal no existe o la identidad difiere, solo se muestra la pantalla de configuración inválida. El alcance es Android. Otra plataforma sin ese contrato queda bloqueada.

OriginGuard protege Dio y el cliente independiente de refresh, rechaza otros orígenes y desactiva redirecciones. Imágenes públicas y Custom Tabs usan circuitos separados. En Staging se oculta Google, se impiden sus rutas de autenticación y el canal nativo rechaza llamadas directas. En Production el propietario debe aportar el identificador público GOOGLE_WEB_CLIENT_ID. La captura financiera nativa queda limitada a Staging.

Android separa Keystore, preferencias, cachés y datos por application ID. El journal además incluye API y cuenta. Si un dispositivo tuvo una compilación QA antigua con destino equivocado, inmovilizarla y revisar sesiones y operaciones pendientes antes de reutilizarlo. No migrar sesiones entre variantes ni eliminar referencias pendientes.
