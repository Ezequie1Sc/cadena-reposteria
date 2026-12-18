# DulceGestión Mobile 3.3.0+16 · Secure Payment Experience

Compatible con el backend 3.6.7 (`4b17c3e`, OpenAPI 3.6.5 de `/movil`), sin cambios en el servidor.

- **Altas de tarjeta**: funcionan en el Sandbox con contexto financiero.
- **Recuperación**: los intentos cuyo resultado se desconoce nunca generan un cobro nuevo automático. Solo un cierre del servidor, cotejado y aceptado por el usuario, permite un nuevo intento con otra llave.
- **Verificación bancaria 3DS**: estados claros. La vista segura existe solo en Staging y está inactiva mientras el backend no la habilite. **No está homologada físicamente.**
- **Calidad**: analyze sin avisos y 283/283 pruebas superadas.

Ver: CHANGELOG, FINANCIAL_SECURITY_ARCHITECTURE, FINANCIAL_RECOVERY_GUIDE, THREE_DS_AUTHENTICATION_GUIDE, SECURITY_REPORT, ANDROID_3DS_HOMOLOGATION_PROTOCOL y ROLLBACK_STRATEGY (todos V3.3.0).
