# Auditoría de autenticación de DulceGestión Mobile V3.1.1

## Alcance y evidencia

Se revisaron el proveedor Riverpod, los adaptadores Google y refresh, el repositorio, las entidades, las pantallas, el botón y modal, las pruebas, el almacenamiento, ambos interceptores, core_providers.dart y MainActivity.kt. Se contrastaron la matriz móvil, el OpenAPI V3.5.0, MOBILE_API_INTEGRATION_V3.5.md y las rutas y servicios de autenticación locales. El directorio inicial declara 3.1.0+6. Git informó que no era un repositorio.

| Incidencia confirmada | Corrección |
|---|---|
| El conflicto llevaba el ID token a la interfaz y se volvía a enviar a Google Link. Cualquier 409 podía abrir el diálogo. | Solo el 409 de correo existente de POST /auth/google habilita la confirmación. El objeto pendiente conserva nonce, sujeto y correo. La segunda selección debe incluir el nuevo nonce, el mismo sujeto y el correo de la cuenta autenticada. Un token anterior falla esa comprobación. |
| El login con contraseña escribía tokens antes de validar el perfil y antes de vincular. La ruta de fallo llamaba al logout global y la de éxito volvía a escribir las credenciales iniciales. | El Bearer temporal viaja explícitamente a las operaciones necesarias. Se verifica el rol de cliente y el indicador activo. La sesión se persiste una vez al completar la operación. Ante fallo se intenta DELETE de la sesión recién emitida. |
| El refresh eliminaba el token usado solo para algunos fallos y podía escribir después del logout. | Se retira el refresh del almacenamiento antes del envío. Una generación de sesión y una cola de escrituras protegen la publicación de la rotación. Los resultados inciertos requieren volver a autenticarse cuando el access token deje de servir. |
| Una respuesta 401 tardía podía iniciar un reintento en una sesión posterior. | El interceptor comprueba la generación de sesión. Mantiene la exclusión de checkout, Checkout Pro y pagos del reintento automático. |
| El diálogo conservaba controladores sin liberarlos y el registro Google omitía el consentimiento. | El formulario dispone de ciclo de vida propio. El registro comprueba los términos y privacidad antes del selector. Cancelar descarta la confirmación pendiente. |

## Verificación de la compilación

El APK debug definitivo declara 3.1.1+7 según su manifiesto binario. La suite Flutter aprobó 124 pruebas. El APK se generó con las versiones Android declaradas en el proyecto y la comprobación física de Google y Checkout Pro permanece pendiente.

## Límites

FastAPI conserva la responsabilidad de validar firma, audiencia, emisor, expiración, nonce y autorización de la vinculación. La comprobación local del contenido del JWT sirve para detectar incoherencias entre selecciones. El Android nativo ya transmitía el nonce mediante setNonce y desactivaba la selección automática.

El contrato local usa un mensaje textual para distinguir el correo existente de otros conflictos. Una traducción o cambio del detalle requiere actualizar el cliente. Cuando falta el identificador de sesión o el servidor resulta inaccesible, la revocación individual puede quedar pendiente en el servidor. Las pruebas de concurrencia cubren un proceso Flutter activo. La interrupción física del proceso durante una escritura del almacenamiento seguro queda fuera de la evidencia obtenida.
