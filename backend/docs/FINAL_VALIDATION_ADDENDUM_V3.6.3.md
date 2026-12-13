# DulceGestión Backend 3.6.3 · Validación final

12 de diciembre de 2026 · **Dictamen final vigente — GO para cerrar el desarrollo local.**

## Corrección y validación definitiva

En `tests/administracion/test_financial_resolution.py` cada trabajador mantiene una conexión durante la operación y publica su PID mediante un evento. El observador comprueba que los PID son distintos y que el ganador pertenece a `pg_blocking_pids` del perdedor. Se eliminó la dependencia de la instantánea de pg_stat_activity. Se mantuvieron los ocho segundos y las aserciones originales.

| Validación sobre PostgreSQL 18.6 aislado | Resultado |
|---|---|
| Cuatro variantes en cinco rondas | 4/4 en cada ronda, 20/20 con bloqueo verificado |
| Tiempos de las rondas en segundos | 10.74, 9.71, 9.40, 9.63 y 9.98 |
| Única suite completa posterior | 1,922/1,922 en 298.92 s |
| Fallos, errores y omisiones | 0 en las seis ejecuciones |

JUnit locales en `.dg-recovery/validation363/`, archivos `sync-1.xml` a `sync-5.xml` y `sync-full.xml`. SHA-256 de este último `752b9b4ae4ec6bc3017729f8370e8b1f14f9f25d8efeff0a108e1429b701e136`. Se confirmó el apagado de la instancia 127.0.0.1:55363.

El ZIP anterior y sus manifiestos quedan en `.dg-recovery/validation363/original363/`. SHA-256 original `25a1c68bb88a8874629749fa28e3c0b7df02a04becb02c4597288b887bbe912f`. La candidata actualizada conserva los informes históricos. Su hash y manifiesto acompañan al ZIP.

Este GO sustituye los dictámenes locales anteriores. No autoriza despliegues ni valida entornos remotos.

## Evidencia histórica previa a la corrección · NO-GO inicial

Una sola ejecución completa en 313.71 s. De 1,922 casos, 1,921 aprobaron, 1 falló, 0 errores y 0 omisiones. Se ejecutaron los 111 casos antes omitidos.

Se utilizó PostgreSQL 18.6 en un clúster nuevo con SCRAM y credenciales sintéticas, 127.0.0.1:55363, base reposteria_audit_test y READ COMMITTED. Se configuraron APP_ENV=test, RUN_POSTGRES_INTEGRATION_TESTS=1 y TEST_DATABASE_URL local. Se confirmó el apagado exclusivo de esa instancia.

| Control | Evidencia |
|---|---|
| REC-01 | Las cuatro variantes de test_decision_under_contention se ejecutaron. Tres aprobaron. Falló [True-True], pago con cierre primero |
| Eventos concurrentes | Aprobaron native_resolution y native_reconcile |
| Migración | El registro confirma upgrade d36000200001 → d36000300001. Aprobaron test_instalacion_y_venta_completa y test_checkout_round_trip |
| RLS | Las tres variantes exitosas comprobaron relrowsecurity en gestion_interna.claves_mp. Aprobó test_wallet_private_schema |
| Downgrade protegido | Aprobó test_terminal_retention_and_scope con rechazo de reversión y conservación de la decisión |

En tests/administracion/test_financial_resolution.py:87 venció el plazo de ocho segundos sin observar el bloqueo esperado mediante pg_blocking_pids. El resultado deja pendiente demostrar esa carrera. No identifica la causa ni demuestra un cobro duplicado. No se corrigió ni se repitió el ensayo. La continuidad de decisiones tras restauraciones y los permisos remotos siguen fuera de esta validación.

Evidencia local en `.dg-recovery/validation363/` con suite.log, server.log y suite.xml. SHA-256 del JUnit `f119528392192d201920dfc490636e6395a5c19be1a64b6069070ca8477db6f1`.

## Diagnóstico focalizado posterior · 12 de diciembre de 2026

Cinco ejecuciones aisladas de `test_decision_under_contention[True-True]` sin modificar el test. Un observador adicional en autocommit identificó los PID. En la conexión de la prueba se contrastó la visibilidad del PID en pg_stat_activity con pg_blocking_pids aplicado directamente al mismo PID.

| Ejecución | PID en espera → bloqueador | Visible en la instantánea | Resultado |
|---|---|---|---|
| 1 | 27804 → 15640 | No | Timeout línea 87 |
| 2 | 30396 → 14296 | Sí | Aprobada |
| 3 | 18104 → 15080 | Sí | Aprobada |
| 4 | 15020 → 22120 | Sí | Aprobada |
| 5 | 26716 → 27588 | Sí | Aprobada |

Contención real por transactionid en 5/5. El observador puede consultar pg_stat_activity antes de que se conecte el segundo trabajador. Al reutilizar la transacción conserva una instantánea sin ese PID, incluso en READ COMMITTED. En la primera ejecución pg_blocking_pids(27804) devolvió [15640] mientras el PID 27804 seguía invisible. En un control con bloqueo asesor, el PID 20852 esperaba a 23680. La consulta original pasó de falso a verdadero tras pg_stat_clear_snapshot() sin liberar el bloqueo.

**Corrección mínima propuesta, pendiente de implementación.** Capturar los PID de ambas sesiones en las transacciones que compiten y consultar directamente si el PID ganador pertenece a pg_blocking_pids del perdedor. Sincronizar la publicación de ambos PID dentro del plazo original. Mantener los ocho segundos y todas las aserciones finales. Así también se excluyen bloqueos ajenos.

**NO-GO para cierre local** hasta corregir y validar el observador. El fallo reproducido es de sincronización de la prueba. No se demostró una carrera del backend ni saturación del entorno. Evidencias en `.dg-recovery/validation363/probe-{1..5}.log`, XML homónimos y `contention-server.log`. Instancia aislada detenida.
