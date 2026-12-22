# Vinculación de Mercado Pago en Staging · V3.9

En Angular, abrir **Configuración → Mercado Pago**. Solo el administrador designado como propietario puede gestionar el vínculo de toda la cadena. La sección informa el ID del vendedor devuelto por Mercado Pago y la vigencia local del acceso. Una revocación externa puede detectarse recién al renovar.

## Preparación para el despliegue autorizado

1. En la aplicación integradora de Mercado Pago habilitar Authorization Code con PKCE S256. Registrar exactamente `https://<dominio-del-panel-de-staging>/mp-callback.html` usando el dominio HTTPS estable de Angular, sin parámetros ni barra final. No usar una URL de previsualización cambiante.
2. En el servidor FastAPI de Staging conservar `APP_ENV=staging`, `MERCADO_PAGO_ENVIRONMENT=test` y `ADMINISTRACION_HABILITADA=true`. Incluir el origen HTTPS del panel en `CORS_ORIGINS`, preservando las entradas actuales.
3. Configurar las siguientes variables exclusivamente en el servidor. No enviar secretos por chat, incluirlos en Angular ni registrar cuerpos de OAuth.

| Variable | Valor |
| --- | --- |
| `MP_OAUTH_OWNER_ID` | ID local de usuario del administrador propietario, distinto del ID de Mercado Pago |
| `MP_OAUTH_CLIENT_ID` | ID numérico de la aplicación integradora |
| `MP_OAUTH_CLIENT_SECRET` | Secreto OAuth de esa aplicación |
| `MP_OAUTH_REDIRECT_URI` | URL exacta registrada en el paso 1 |
| `MP_OAUTH_ENCRYPTION_KEY` | Clave Fernet persistente e independiente del correo. Generar con `Fernet.generate_key()` en un entorno seguro y conservar en el gestor de secretos |

4. Aplicar `alembic upgrade head` mediante el procedimiento de Staging. Comprobar una única revisión `d39000100001` sobre `d38000100001` y el acceso del rol privado de FastAPI a `gestion_interna.mp_oauth`. No otorgar acceso a roles públicos.
5. Verificar que Angular sirve los archivos estáticos `/mp-callback.html` y `/mp-callback.js` y que la plataforma omite los parámetros del retorno en logs y analítica. La ventana de retorno limpia la URL, utiliza un canal de mismo origen y entrega el código a la pestaña autenticada. El JWT administrativo permanece en la pestaña original.
6. Con una cuenta de prueba, conectar y comprobar el ID esperado. Cancelar un segundo intento después de desconectar. Verificar la pérdida de acceso local y los eventos de auditoría sin crear órdenes.

## Contrato y recuperación

Bajo `/administracion/mercado-pago`, GET consulta el estado. Los POST `/autorizar`, `/renovar` y `/desconectar` exigen autenticación reciente de cinco minutos. El POST `/callback` requiere la misma sesión que inició la autorización. El estado solo se acepta durante diez minutos y queda consumido antes del intercambio incluso ante cancelación o error. Una autorización nueva sustituye la anterior.

El servidor solicita `test_token=true` y exige `live_mode=false` explícito. La renovación se ofrece desde siete días antes de vencer y se realiza bajo demanda al resolver el vendedor. No hay tarea periódica nueva. Si se pierde la respuesta de renovación, la concesión queda bloqueada para evitar reutilizarla. Actualizar el estado y volver a vincular después de desconectar. Si falla el cifrado, primero restaurar la clave original. La desconexión borra el material local y evita que una respuesta antigua reactive el vínculo. El propietario debe revocar por separado el permiso en Mercado Pago si desea retirarlo también allí.

## Límites financieros

La vinculación es independiente de la creación de órdenes. El resolver de Checkout Pro devuelve la identidad y credencial de prueba del vendedor para prevalidación interna, sin generar un perfil habilitado para cobrar. Checkout API Native con Orders rechaza el uso de OAuth hasta validar ese producto. No hay sustitución automática del vendedor, retiro, comisión de plataforma ni captura de tarjeta del propietario.

Conservar los perfiles, claves de webhook y contextos originales de V3.7. Para habilitar pagos futuros se debe homologar cada producto con su aplicación, verificar public key, firma, ambiente y vendedor, y fijar el contexto de la operación antes de emitirla. Confirmar en pruebas que el vendedor vinculado sea el receptor directo. No sustituir credenciales en intentos previos.

## Documentación oficial

- [Authorization Code y PKCE](https://www.mercadopago.com.mx/developers/es/docs/security/oauth/creation)
- [Intercambio y rotación de tokens de prueba](https://www.mercadopago.com.mx/developers/es/reference/authentication/oauth/_oauth_token/post)
- [OAuth de vendedor en integraciones de checkout](https://www.mercadopago.com.mx/developers/es/docs/split-payments/split-1-1/integration-configuration/integrate-marketplace)
- [Diferencias entre Payments y Orders](https://www.mercadopago.com.mx/developers/es/docs/checkout-api-orders/resources/migrate-payments-to-orders)
