# Auditoria independiente de seguridad e integridad financiera V3.6.3

Fecha: 2026-12-12
Linea base Git: `687c02748d18b198537c3b1754d173aaa31e8c0d`
Rama: `main`
Candidato: V3.6.3

## 1. Resumen ejecutivo

El candidato presenta una implementacion coherente de idempotencia por UUID, aislamiento financiero por usuario/pedido/perfil y cierre terminal durable para pagos nativos y altas de tarjeta. Las verificaciones independientes disponibles no encontraron una vulnerabilidad explotable ni un cobro externo. Tampoco se modifico codigo ni se conecto a servicios remotos.

La suite local independiente termino con 1811 pruebas aprobadas y 111 omitidas. Las 31 pruebas ejecutables de la seleccion focalizada pasaron y 38 quedaron omitidas por ausencia de opt-in PostgreSQL. Las dos especificaciones OpenAPI son identicas entre si y contienen 142 rutas y 183 operaciones.

Resultado principal:

- No se confirma una vulnerabilidad en el alcance revisado.
- La continuidad REC-01 parece cerrada en condiciones de base de datos y despliegue previstas.
- No puede declararse totalmente cerrada sin habilitar y ejecutar las pruebas PostgreSQL desechables con contencion real.
- El contexto financiero identifica usuario, aplicacion, ambiente y vendedor, pero no identifica una continuidad unica de base de datos ni es una credencial de autenticacion.
- Una restauracion de base de datos que conserve el perfil pero pierda decisiones terminales puede reabrir escenarios historicos; esto es una condicion operativa, no una vulnerabilidad demostrada por si sola.

## 2. Alcance y metodologia

Se audito el workspace autorizado sin:

- modificar codigo, pruebas, migraciones, configuraciones ni documentacion previa;
- realizar cambios de rama, commits, push o pull request;
- migrar Supabase, Render o instancias remotas;
- contactar Mercado Pago;
- enviar webhooks externos;
- ejecutar cobros o altas reales;
- leer `.env` privados o usar credenciales remotas.

Se revisaron el estado Git, cambios rastreados y no rastreados, codigo financiero, migracion, pruebas, JUnit, OpenAPI, archivos .gitignore, ZIP, manifiesto y respaldo. Se ejecuto `pip check`, pruebas locales y de integracion disponibles, comprobaciones Alembic y el verificador del artefacto.

## 3. Evidencias reproducibles

### Dependencias

`pip check` paso sin requisitos rotos.

### Git

- HEAD: `687c02748d18b198537c3b1754d173aaa31e8c0d`
- Rama: `main`
- Estado previo: cambios rastreados y archivos nuevos ya presentes; no se atribuyen a esta auditoria.
- No se realizaron cambios durante la auditoria; el unico documento nuevo creado sera este informe.

### PostgreSQL

`alembic heads` reporto `d36000300001 (head)`.
La revision local actual reportada fue `d36000200001`.
No se habian habilitado las pruebas PostgreSQL desechables en la ejecucion independiente:

- Puerto 55363 no respondio a `pg_isready`.
- Las ejecuciones independientes omitieron las pruebas que requieren `TEST_DATABASE_URL` y `RUN_POSTGRES_INTEGRATION_TESTS=1`.

Las pruebas registradas por el candidato afirman haber usado PostgreSQL 18.6 local, pero esa afirmacion no fue reproducida con una instancia nueva y viva en esta auditoria.

### Suite independiente

Ejecucion completa:

- 1811 aprobadas
- 111 omitidas
- 0 fallos
- 0 errores

Seleccion focalizada:

- 31 aprobadas
- 38 omitidas
- 0 fallos
- 0 errores

La omision mas importante fue PostgreSQL. Por ello no se declara contenida cualquier carrera real hasta habilitar las variables sintéticas y un cluster desechable.

### Identificadores de pruebas

Los XML declarados contienen:

| XML | Casos XML | Fallos | Errores | Omitidas |
|---|---:|---:|---:|---:|
| Baseline V3.6.3 | 1899 | 0 | 0 | 0 |
| Final V3.6.3 | 1922 | 0 | 0 | 0 |
| Focalizado V3.6.3 | 80 | 0 | 0 | 0 |

Comparacion por identificador exacto: no se detectaron eliminaciones entre las 1898 claves únicas del XML base y las 1921 claves únicas del XML final. Se agregaron 23 identificadores únicos. La diferencia de conteo entre nodos y claves únicas proviene de parametrizacion o nombres repetidos.

## 4. Comparacion de pruebas

No se encontraron:

- eliminaciones de pruebas en la comparacion disponible;
- fallos o errores en los XML proporcionados;
- cambios de assertions revisados como debilitamiento evidente;
- afirmaciones de cobro externo real.

Limitacion: los XML no prueban por si solos que sus fixtures usaran PostgreSQL real; las omisiones locales confirman que varias pruebas estaban deshabilitadas sin opt-in.

## 5. Auditoria REC-01

### Implementacion

La migracion crea una unica decision por clave en `gestion_interna.claves_mp`, con:

- clave primaria;
- usuario obligatorio;
- pedido opcional, usado para pagar y no para altas;
- contexto obligatorio;
- cierre booleano;
- huella opcional de token;
- ausencia de caducidad;
- restricción de que una decisión cerrada no tenga huella.

La insercion de decisiones utiliza `ON CONFLICT DO NOTHING`, seguida de una lectura del ganador. En PostgreSQL espera el commit del ganador en READ COMMITTED. Comprueba usuario, pedido, contexto y estado cerrado.

Archivos principales:

- `app/modules/payments/financial_keys.py`
- `app/modules/payments/checkout.py`
- `app/modules/payments/native_routes.py`
- `alembic/versions/d36000300001_financial_keys.py`
- `tests/administracion/test_financial_resolution.py`

### Garantias revisadas

- Unicidad por clave UUID: garantizada a nivel de PRIMARY KEY.
- Exclusión creación/resolucion: el ganador se identifica y una decisión cerrada difiere de una decisión abierta.
- Persistencia terminal: `cerrada=true` no expira ni tiene caducidad.
- Usuario: el registro incluye `usuario_id` y la compatibilidad exige coincidencia.
- Pedido: `pedido_id` participa en la identidad y se verifica contra la operacion.
- Pagos y altas: el pedido nulo identifica exclusivamente altas.
- Perfil financiero: el contexto participa en la identidad.
- Rollback: los flujos decorados con `@atomic` hacen rollback ante excepciones.
- Solicitudes tardias: una decision ya cerrada mantiene el rechazo de reactivacion.
- Reinicios: la decision persiste en PostgreSQL.
- Transacciones no confirmadas: la prueba conceptual depende de READ COMMITTED y de una lectura posterior al conflicto.

### Interpretacion de CERRADA_SIN_ENVIO

`CERRADA_SIN_ENVIO` significa que la resolucion encontro una operacion nueva o historica no enviada y persistio una decision cerrada antes de permitir cualquier nuevo envío. El flujo de resolucion no llama Mercado Pago ni crea un order externo.

Se considera:

- cierre confirmado localmente;
- reintentos posteriores rechazados por diferencia de `cerrada=false`;
- ausencia de registro local no equivale a ausencia demostrada de operación externa, por lo que la resolucion de incertidumbre exige metodo operativo adicional en escenarios historicos.

Dictamen REC-01: GO condicionado para escenarios nuevos dentro de una base duradera y sin restauraciones o degradaciones. No-GO para declaracion absoluta de cierre por ausencia de pruebas PostgreSQL independientes.

## 6. Auditoria de concurrencia

La prueba `test_decision_under_contention` usa dos hilos y verifica bloqueos mediante `pg_blocking_pids`, segun su implementacion. La revisión independiente no la ejecuto porque el cluster local no estaba disponible y no leyó credenciales privadas.

Escenarios cubiertos por diseño o pruebas existentes:

- creación gana el bloqueo;
- resolución gana el bloqueo;
- creación original después del cierre;
- dos resoluciones;
- dos creaciones;
- UUID compartido pago/alta;
- dos UUID en el mismo pedido;
- rollback del primer escritor;
- respuesta de resolucion perdida;
- repeticion de resolucion;
- webhook concurrente;
- conciliacion concurrente;
- reserva vencida;
- pedido confirmado.

La contencion real no pudo verificarse en esta auditoria independiente. No hay evidencia que permita afirmar que todas las carreras fueron ejecutadas sobre conexiones PostgreSQL independientes.

## 7. Auditoria de contexto financiero

La API expone `GET /movil/pagos/contexto`. El valor es SHA-256 de:

- entorno de aplicacion;
- entorno Mercado Pago;
- Application ID;
- Collector ID;
- identificador de usuario.

Se valida en creaciones y resoluciones cuando se suministra. La API permite omitir el encabezado en creación por compatibilidad con clientes antiguos. Sin embargo, el UUID todavía se registra en `claves_mp` y las decisiones abiertas/cerradas siguen aplicandose; esta omision no desactiva la unicidad ni reactiva un UUID cerrado.

La resolucion exige el encabezado por contrato HTTP y rechaza 64 caracteres no hexadecimales en Pydantic.

Limitaciones:

- no es autenticación;
- no firma ni acredita una operación;
- no contiene fingerprint de restauracion o continuidad de base;
- una restauracion que preserve el mismo perfil conserva el valor y puede seguir coincidendo aun si perdio decisiones terminales;
- no identifica exclusivamente la base de datos real.

## 8. Compatibilidad historica

Las creaciones antiguas sin `X-Financial-Context` no evadieron:

- unicidad de UUID;
- aislamiento por usuario;
- aislamiento por pedido;
- cierre terminal;
- incompatibilidad de perfil.

Riesgos evaluados:

- reactivar UUID cerrados: no permitido por la identidad cerrada en `decide`;
- crear operaciones despues de resolucion: bloqueado por diferencia cerrada/abierta;
- evadir unicidad: no observado;
- reutilizar tokens: huella se registra por operacion en el registro y el alta exige correspondencia; tokens historicos anteriores a la migracion no tienen garantía demostrable;
- introducir intento incompatible: bloqueado por usuario, pedido, perfil o contexto.

La operacion coordinada V3.6.2 -> V3.6.3 sigue siendo condicion operativa. Antes de habilitar resoluciones deben verificarse migracion aplicada, proceso actual de los escribanos y ausencia de transacciones antiguas concurrentes.

## 9. Auditoria de migracion

Revision: `d36000300001`, reemplaza a `d36000200001`.

La migracion:

- crea clave primaria;
- crea foreign key de usuario;
- crea foreign key de pedido;
- exige contexto de 64 caracteres;
- habilita RLS;
- revoca permisos a PUBLIC, anon y authenticated;
- usa downgrade bloqueante y rechaza eliminar decisiones existentes;

El downgrade ejecuta `LOCK TABLE ... ACCESS EXCLUSIVE` y levanta excepcion si existe cualquier decision. Esto preserva datos financieros existentes.

Limitaciones reales no verificadas:

- privilegios efectivos de roles de deployment;
- roles con BYPASSRLS;
- permisos heredados;
- configuracion de RLS en Staging/Production;
- ejecución remota.

No se declaran verificadas las instalaciones Staging o Production.

## 10. Auditoria de seguridad

No se confirmaron vulnerabilidades explotables en el alcance revisado.

Controles observados:

- claves idempotentes a nivel de base;
- validacion UUID;
- headers de contexto y longitud;
- aislamiento por cliente;
- redaccion de tokens por uso de `SecretStr`;
- huella SHA-256 sin persistir el token;
- RLS habilitado y privilegios PUBLIC restringidos;
- comprobaciones de procedencia de tarjetas;
- validacion de merchant, collector, moneda, importe y referencia en pagos;

Limitaciones:

- el contexto no es autenticacion;
- un escaneo de secretos limitado no demuestra ausencia absoluta;
- no se evaluaron privilegios reales remotos;
- no se habilitaron pagos externos.

## 11. Verificacion OpenAPI

Se verificaron:

- `docs/openapi.json`;
- `docs/DulceGestion-Backend-V3.6.3-OpenAPI.json`.

Ambas contienen 142 rutas y 183 operaciones y son byte/estructura identicas al cargar JSON.

Las tres rutas nuevas estan registradas:

- `GET /movil/pagos/contexto`;
- `POST /movil/pedidos/{oid}/pagos-nativos/resolucion`;
- `POST /movil/cartera/tarjetas/resolucion`.

Las resoluciones exigen `Idempotency-Key` y `X-Financial-Context`; no tienen cuerpo financiero.

No se pudieron verificar fisicamente interfaces Flutter antiguas o nuevas desde este backend.

## 12. Integridad de artefactos

### ZIP final

- Tamaño: 1802337 bytes
- Archivos: 396
- SHA-256 esperado y obtenido: `25a1c68bb88a8874629749fa28e3c0b7df02a04becb02c4597288b887bbe912f`
- CRC y manifiesto: verificados por `scripts/verify_release_363.py`
- El verificador confirmó que el ZIP coincide con el manifiesto y los archivos locales.

### Respaldo

- `.dg-recovery/source363.zip`
- SHA-256 esperado y obtenido: `07e9519c9195d92bb78e31440257aa43c30e7a55b1d480c13b63e0e760abc939`

El respaldo tuvo un hash coincidente con el declarado. La integridad de cada entrada no se imprimio ni se amplió con un escaneo exhaustivo externo.

### Archivos privados

El `.gitignore` protege `.env*`, claves, credenciales, secretos y artefactos locales. Las excepciones V3.6.3 permiten documentación versionada especifica. No se encontró evidencia de credenciales impresas en el resumen local.

Un escaneo limitado no puede garantizar ausencia absoluta de secretos.

## 13. Hallazgos clasificados

| ID | Tipo | Severidad | Evidencia | Impacto | Confianza | Estado |
|---|---|---|---|---|---:|---|
| R-01 | Riesgo operativo | MEDIUM | Contexto no incluye identidad de base de datos | Una restauracion que conserve perfil puede no detectar perdida de decisiones terminales | 9/10 | Abierto |
| R-02 | Limitacion externa | MEDIUM | No se ejecuto pg_blocking_pids ni PostgreSQL vivo | No se demuestra contencion independiente real | 9/10 | Pendiente de habilitacion |
| R-03 | Limitacion externa | LOW | Staging/Production no fueron consultados | Privilegios efectivos y RLS real no pueden certificarse | 10/10 | Pendiente |
| R-04 | Hipotesis no demostrada | LOW | Reutilizacion de tokens historicos anterior a la migracion | Posible falta de huella para operaciones antiguas | 7/10 | Pendiente de conciliacion |

No se clasificaron como vulnerabilidades confirmadas:

- falta de contexto en cliente antiguo;
- ausencia de registro tras caida;
- incertidumbre de proveedor;
- restauracion historica.

## 14. Riesgos residuales

- Caida después del commit y antes del envío: el intento puede existir sin orden externa; requiere recuperacion por UUID.
- Caida después del envío y antes de persistir el resultado: requiere conciliacion y revisión operativa.
- Customer creado sin respuesta persistida: estado incierto de cartera.
- Alta de tarjeta sin vinculo local: revisión operativa.
- Intento financiero sin identificador externo: bloqueado o conciliable, segun evidencia.
- Webhook tardio o fuera de orden: el código aplica version, referencia y estados; requiere seguimiento operativo.
- Restauracion con perfil igual pero decisiones perdidas: no detectable solo por contexto.

## 15. Condiciones de despliegue

Antes de desplegar:

1. Ejecutar upgrade en base desechable y comprobar todos los privilegios efectivos.
2. Ejecutar downgrade solo en base sin decisiones; confirmar que el downgrade rechaza decisiones existentes.
3. Habilitar PostgreSQL local sintético y ejecutar las carreras con conexiones independientes y `pg_blocking_pids`.
4. Ejecutar el XML completo con 1899/1922 identificadores frente a la base real opt-in.
5. Verificar coordinadamente que no existan procesos V3.6.2 creando decisiones fuera de la migracion.
6. Acordar procedimiento de backup/restauracion para evitar pérdida de `claves_mp`.
7. Habilitar resoluciones solo después de que el procedimiento operativo pueda distinguir CERRADA_SIN_ENVIO de incertidumbre externa.
8. No habilitar pagos nativos Production ni realizar homologacion externa desde el backend.

## 16. Preparacion Flutter

El backend ofrece suficientes señales basicas:

- contexto persistente;
- UUID en headers;
- recuperacion por UUID;
- resolución explicita;
- importe y moneda;
- estados y acciones;
- recuperación de cartera.

Condiciones pendientes para Flutter:

- journal versionado completo;
- reemplazo atomico de UUID;
- comportamiento ante respuestas contradictorias;
- reintentos limitados;
- conservacion de referencias historicas;
- cambio de cuenta/perfil;
- reinicio tras incertidumbre;
- validacion Android.

Los ítems SDK-01, MP-ENV-01 y ART-01 no pueden cerrarse desde este backend.

## 17. Dictamenes finales

| Dictamen | Resultado | Condicion para cambiar |
|---|---|---|
| Cierre local Backend V3.6.3 | GO condicionado | Ejecutar PostgreSQL real desechable y contencion independiente |
| REC-01 escenarios nuevos | GO condicionado | Confirmar carreras reales y procedimiento de backup |
| Recuperacion referencias historicas | NO-GO condicionado | Evidencia operativa para distinguir registros locales de operaciones externas |
| Preparacion rama y PR | GO condicionado | Mantener cambios actuales y documentar limitacion PostgreSQL |
| Migracion Staging | NO-GO hasta verificacion | Aplicar upgrade desechable y verificar privilegios efectivos |
| Despliegue Staging | GO condicionado | Aprobar migracion y carrera PostgreSQL |
| Integracion Flutter V3.2.4+13 | NO-GO condicionado | Implementar/reprobar journal, reinicio y respuestas contradictorias |
| Validacion no transaccional | NO-GO condicionado | Pruebas reales con red y proveedor en entorno Sandbox |
| Checkout Pro | GO local condicionado | Sin cambios incompatibles observados |
| SPEI | GO local condicionado | Sin cambios incompatibles observados |
| Contra entrega | GO local condicionado | Sin cambios incompatibles observados |
| Cartera digital | GO condicionado | Verificar alta incierta y privilegios reales |
| Homologacion Sandbox | NO-GO | Requiere validacion externa de SDK/MP |
| Recuperacion financiera operativa | GO condicionado | Procedimiento ejecutado sobre datos sintéticos y reales aislados |
| Production | NO-GO | No habilitar hasta cerrar staging, migracion, rollback y operacion |
| Pagos nativos reales Production | NO-GO | Requiere aprobacion de entorno, homologacion y SDK móvil |

No se declara certificacion PCI DSS, 3DS, homologacion financiera ni validacion Android fisica.

## 18. Archivos modificados durante la auditoria

Solo se creo:

- `docs/INDEPENDENT_SECURITY_AUDIT_V3.6.3.md`

No se modificaron codigo fuente, pruebas, migraciones, configuraciones, documentación previa, ZIP, respaldos, ramas o commits.
