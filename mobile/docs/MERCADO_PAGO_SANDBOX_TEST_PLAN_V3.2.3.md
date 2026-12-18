# Plan manual de homologación · pendiente

Responsable de ejecución y custodia de evidencias — propietario. Usar dispositivo controlado, datos sintéticos y tarjetas de prueba oficiales de Mercado Pago. El propietario introduce las credenciales. Antes de cualquier operación verificar paquete, hash, perfil de pruebas, stock inicial y ausencia de pendientes. Suspender ante entorno incorrecto, importe discrepante o riesgo de duplicación.

| Caso | Pasos | Evidencia y aceptación | Estado |
|---|---|---|---|
| A | Instalar QA autorizada, comprobar coexistencia y abrir Configuración | Paquete .staging, 3.2.3+12, indicador STAGING, servidor de pruebas, datos separados | Pendiente |
| B | Entrar con QA01, revisar capacidades, cerrar y repetir con QA02 | Google ausente, Checkout Pro inactivo, nativo y cartera activos, cuentas separadas | Pendiente |
| C | Alta independiente de Visa y Mastercard, cambiar predeterminada, cancelar y confirmar una baja, reiniciar | Una alta por intención, marca y últimos cuatro correctos, baja y predeterminada persistentes. Sin datos cruzados al cambiar de titular | Pendiente |
| D | Elegir sucursal, producto, modalidad y cotización. Confirmar pedido, elegir tarjeta nueva y completar campos oficiales | Un pedido, un intento, importe y moneda idénticos, pago aprobado, pedido confirmado, reserva aplicada, inventario descontado una vez | Pendiente |
| E | Repetir con tarjeta guardada y CVV nuevo | Verificar tipo y marca identificables sin suposiciones, UUID interno correcto, una aplicación a inventario. Si faltan metadatos detener y registrar bloqueo | Pendiente |
| F1 | Cancelar captura. Probar rechazo controlado en otra compra | Cancelación sin POST. Rechazo solo reintentable con permiso explícito y captura nueva | Pendiente |
| F2 | Separar pruebas de desconexión antes y después del envío, timeout, cierre forzado, caducidad y reinicio | Mismo UUID en consultas, sin otro POST. Consultar pedido y alta con el titular original. Aislar QA02. No repetir hasta conciliación | Pendiente |
| G | Con el responsable backend revisar recepción y firma de eventos en registros autorizados. Validar duplicados y desorden en entorno aislado | Verificar identidad y monto mediante consulta al proveedor, una transición efectiva, reserva y venta consistentes. Firma inválida sin efecto. No reenviar eventos reales | Pendiente |

Registrar por caso fecha, versión, hash, dispositivo, cuenta alias, ID interno, tiempos, estado previo y final, existencias, responsable y dictamen. Adjuntar solo evidencia redactada. Respetar FLAG_SECURE. No almacenar datos de captura, claves ni cuerpos financieros. Ante discrepancia detener el escenario y revisar el intento original antes de continuar.
