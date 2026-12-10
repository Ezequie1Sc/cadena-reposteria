# Integración móvil con autenticación y pagos

Para Google, comienza con POST /auth/google/challenge sin cuerpo. Pasa el nonce devuelto a la solicitud de credencial del SDK. En el backend el desafío caduca en cinco minutos y se consume dentro de la operación que logra iniciar sesión o vincular la cuenta. Solicita un desafío nuevo cuando vuelvas a autenticar con Google.

El login tradicional conserva su respuesta previa. Para solicitar una sesión renovable, agrega `"persistent_session": true` al cuerpo de POST /auth/login. POST /auth/google acepta `{"id_token":"<credencial del SDK>"}`. Si el correo ya pertenece a otra cuenta, el cliente recibe 409. Debe iniciar sesión con su cuenta actual y llamar a POST /auth/google/link con Bearer, id_token y password. Para completar nombre, apellido o teléfono usa PATCH /auth/me.

Una sesión renovable devuelve `{"access_token":"<JWT>","refresh_token":"<secreto opaco>","token_type":"bearer"}`. Guarda los secretos en el almacén seguro del dispositivo. Ante expiración, envía `{"refresh_token":"<secreto vigente>"}` a POST /auth/refresh. Coordina todas las llamadas pendientes con una sola renovación. Sustituye juntos ambos tokens antes de reanudar las solicitudes. La reutilización del secreto anterior revoca el dispositivo, incluso si la primera respuesta se perdió en tránsito. En ese caso solicita de nuevo el login.

GET /auth/sessions devuelve los identificadores de sesiones vigentes. DELETE /auth/sessions/{session_id} revoca un dispositivo. POST /auth/logout mantiene el cierre global histórico.

Las respuestas de sesión renovable también incluyen session_id para identificar el dispositivo actual. Cada elemento de GET /auth/sessions contiene id, creada, ultima_actividad y vence. La actividad refleja la emisión o renovación más reciente.

## Flujo de Checkout Pro

1. Obtén la cotización mediante POST /movil/cotizaciones. Usa un método ofrecido para la sucursal y modalidad. Crea una sola reserva mediante POST /movil/checkout con Idempotency-Key.
2. Llama a POST /movil/pedidos/{oid}/checkout-pro con Bearer y una clave propia para ese intento. Conserva la misma clave al reintentar. Abre el campo checkout_url de la respuesta en la interfaz externa oficial y comprueba que la apertura tuvo éxito. Un error de apertura requiere ofrecer reintento.
3. Al regresar, consulta GET /movil/pedidos/{oid}/checkout-pro?pago_id={pago_id}. Representa PENDIENTE y EN_PROCESO como pendientes. Muestra éxito únicamente con estado APROBADO. RECHAZADO, CANCELADO y VENCIDO tienen resultados distintos. Una respuesta HTTP 503, un tiempo de espera o la pérdida de conexión dejan el resultado sin confirmar. Conserva el pedido y consulta de nuevo.
4. Si checkout_url es null, consulta estado y vigencia. Evita abrir una pantalla de verificación como sustituto de un lanzamiento fallido. Un retorno exitoso del navegador tampoco acredita fondos.

El esquema CheckoutResponse incluye pago_id, estado, estado_checkout, checkout_url y vence. El contrato completo está en [OpenAPI V3.5](DulceGestion-Backend-V3.5.0-OpenAPI.json).

Ejemplo de un intento pendiente tras iniciar la sesión, con identificadores ficticios:

```json
{
  "pago_id": 17,
  "estado": "PENDIENTE",
  "estado_checkout": "PENDIENTE",
  "checkout_url": "https://www.mercadopago.com.mx/checkout/v1/redirect?order_id=ORDTEST",
  "vence": "2026-12-08T18:30:00Z"
}
```

```mermaid
sequenceDiagram
    participant F as Flutter
    participant B as FastAPI
    participant M as Mercado Pago
    F->>B: Cotizar, reservar e iniciar checkout
    B->>M: Crear order con clave persistida
    M-->>B: ID y checkout_url
    B-->>F: Intento pendiente y URL
    F->>M: Abrir checkout alojado
    M-->>F: Retorno al dispositivo
    M->>B: Notificación firmada
    B->>M: Consultar transacción
    F->>B: Consultar intento por pedido y pago
    B-->>F: Estado persistido
```
