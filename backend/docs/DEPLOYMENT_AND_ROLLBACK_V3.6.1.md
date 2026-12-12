# Despliegue y reversión

La revisión Alembic continúa en d36000100001. El nuevo contexto del intento cabe en solicitud_orden. Las claves de inscripción, restricciones compuestas y RLS ya existen. Los datos históricos se conservan y los intentos sin contexto financiero requieren revisión.

Para un despliegue autorizado, compruebe el respaldo y su SHA-256, exporte el contrato, valide /health y mantenga ambas capacidades apagadas inicialmente. Pruebe primero en staging con base dedicada. En caso de incidencia apague ambos permisos de creación y mantenga credenciales e identidad para recuperar y conciliar.

Antes de volver al binario V3.6.0 cierre o derive a revisión las operaciones en curso y coordine con Flutter la pérdida de los nuevos GET. El rollback de aplicación no exige downgrade de la base. Una respuesta perdida sigue requiriendo conciliación.

Validación final realizada sobre PostgreSQL 18.6 aislado en loopback:
1,883 pruebas aprobadas, cero omisiones. Detenga el clúster temporal creado para
la auditoría después de completar las evidencias. No use el clúster ni sus credenciales
fuera de la sesión de pruebas.
