# Preparación de Liberación — DulceGestión Mobile V3.2.1+10

| Capacidad | Estado |
| :--- | :--- |
| Google Sign-In (Android Credential Manager + `nonce`) | OPERATIVO (sin regresiones) |
| Sesiones persistentes y refresh single-flight | OPERATIVO (sin regresiones) |
| Checkout Pro (`www.mercadopago.com.mx`, `www.mercadopago.com`) | OPERATIVO |
| Consulta dinámica `GET /movil/pagos/capacidades` | IMPLEMENTADO LOCALMENTE / VALIDADO CON PRUEBAS AUTOMATIZADAS |
| Pagos nativos con tarjeta y cartera digital | IMPLEMENTADO LOCALMENTE / PENDIENTE DE HOMOLOGACIÓN EXTERNA |
| SDK Android Mercado Pago Core Methods (`1.0.4`) | PENDIENTE DE HOMOLOGACIÓN EXTERNA |
| 3D Secure 2.0 Android | DESHABILITADO EN PRODUCCIÓN (`NO_DISPONIBLE`) |
| Recuperación sin `pid` | BLOQUEO SEGURO IMPLEMENTADO — ver `BACKEND_RECOVERY_REQUIREMENTS_V3.2.1.md` |
