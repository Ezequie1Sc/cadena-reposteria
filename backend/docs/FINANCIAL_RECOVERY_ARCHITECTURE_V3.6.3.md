# REC-01 · Decisión de admisión en PostgreSQL

Flutter puede interrumpirse después de verificar el journal y antes de enviar. Una consulta negativa también es compatible con un POST en tránsito. Ni una espera ni dos lecturas distinguen ambos casos. Un bloqueo solo en memoria se pierde al reiniciar. Un bloqueo de pedido tampoco cubre una cartera inexistente. Por eso d36000300001 conserva una decisión única en gestion_interna.claves_mp. No hay backfill ni TTL.

## Qué prueba cada registro

| Evidencia local | Conclusión | Límite |
|---|---|---|
| Sin fila | Desconocido | Puede existir historial 3.6.2 o trabajo sin confirmar |
| cerrada=true | El servidor descartó ese UUID antes de admitir el envío financiero | No demuestra que el cliente nunca transmitiera |
| cerrada=false | La creación ganó la exclusión | No demuestra envío, recepción ni éxito |
| Intento CREANDO o alta sin tarjeta | Persistido, posiblemente en vuelo | Una caída antes o después de la red puede ser indistinguible |
| CONCILIACION, discrepancia o identidad incompleta | Bloqueo | Consultar fuente autorizada |
| Estado terminal verificado | Aplicar la matriz móvil | El resultado financiero y la entrega comercial se validan por separado |

La clave primaria cubre los UUID nuevos de ambas operaciones en la misma base. La identidad incluye usuario, pedido (NULL solo para alta) y SHA-256 de entorno de aplicación, ambiente MP, aplicación, collector y usuario. El contexto permite comparar, no autentica. La huella única del token por ambiente MP y vendedor impide reutilizarlo en otro intento nuevo de ese ámbito. No permite recuperar el token. No cubre tokens históricos ni bases independientes. Proteger las huellas como datos internos.

## Transacciones

1. Autenticar y comprobar capacidad y contexto. El contador de frecuencia confirma su propia transacción antes de los locks financieros.
2. Pago bloquea cliente compartido, pedido y venta. La reserva toma además el advisory lock de idempotencia. El cierre busca la clave histórica, valida oferta, fase, líneas, importe, vigencia, método e historial. Una creación nueva registra clave, pago, intento e idempotencia en un commit. Solo el primer creador envía la Order. La validación de tarjeta guardada puede hacer un GET previo.
3. Alta y cierre compiten por INSERT ON CONFLICT DO NOTHING. Antes de crear un customer se confirma la clave junto a la cartera CREANDO. Con cartera existente se serializa en su fila y se confirma el alta antes del POST. El índice parcial de altas limita a una abierta por cartera. Una caída durante la creación de customer puede dejar una clave sin alta. Mantener revisión.
4. Tras esperar al ganador, otra sentencia READ COMMITTED lee la decisión. Un contexto diferente o decisión opuesta produce conflicto. En un rollback sin commit no se devuelve autorización. El cierre se puede consultar repitiendo la resolución con la misma clave mientras siga siendo elegible. Una nueva operación implica reevaluar todo.
5. El webhook verifica firma y vuelve a leer el recurso. La aplicación bloquea pedido y venta, contrasta identidad, referencia, monto, moneda y versión y registra el evento con el efecto comercial. La conciliación de Orders nativas consulta sin recrear. Una aprobación tardía puede recuperar una reserva de recogida solo bajo las condiciones de recoverable_reservation. Si no se puede aplicar, pasa a revisión.

```mermaid
sequenceDiagram
    participant F as Flutter
    participant A as API
    participant D as PostgreSQL
    participant M as Proveedor
    F->>A: POST resolución K
    A->>D: Validar y disputar K
    alt cierre confirmado
        D-->>A: COMMIT cerrada
        A-->>F: CERRADA_SIN_ENVIO
        F->>A: POST original K tardío
        A-->>F: 409
    else creación ganó
        D-->>A: clave ocupada o historial
        A-->>F: 409 y conservar K
        Note over A,M: Solo el creador inicial puede enviar
    end
```

## Condiciones de seguridad

Todos los escritores deben ejecutar 3.6.3 antes de admitir resoluciones. Una versión anterior ignora la tabla. No restaurar una copia que pierda decisiones ni purgar claves, intentos o altas. Si cambia base, perfil u origen, suspender altas y cobros hasta demostrar continuidad. Riesgo residual de respuestas externas tardías y de historiales incompletos. No existe garantía de exactamente una ejecución fuera de la base.
