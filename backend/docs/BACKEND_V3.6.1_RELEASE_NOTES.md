# Backend V3.6.1

Agrega recuperación autenticada de pagos y altas mediante la clave original. Mantiene el esquema NativePayment para el pago y agrega EnrollmentRecovery para el alta. El backend permite homologación explícita en staging o test con cuentas de prueba. La configuración de producción sigue cerrada. La guía Android conserva el bloqueo de challenge. [Integración móvil](MOBILE_API_INTEGRATION_V3.6.1.md) · [Preparación de staging](MERCADO_PAGO_SANDBOX_SETUP.md)

Validación final con PostgreSQL 18.6 aislado: 1,883 pruebas aprobadas, cero fallos,
cero errores y cero omisiones. La homologación externa y 3DS siguen pendientes.
