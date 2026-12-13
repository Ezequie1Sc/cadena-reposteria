# Integración de recuperación · Flutter 3.2.4+13

Partir del journal cifrado 3.2.3+12. Conservar separación por cuenta, origen y ambiente. Serializar por pedido o alta y mantener la exclusión durante la decisión del usuario. Comparar el contexto antes de transmitir y después de restaurar sesión. Persistir de forma atómica el cambio de UUID y releerlo antes del POST. No persistir tokens, CVV, PAN ni respuestas crudas. Mantener el UUID anterior asociado a la decisión para auditoría interna.

| Evidencia | Acción móvil |
|---|---|
| Reinicio, desconexión o POST sin respuesta | Recuperar por GET con la clave original. No repetir la creación |
| 404 y perfil, origen, cuenta y journal completos y coincidentes | Ofrecer solicitar resolución para K. Conservar K mientras se espera |
| Cierre sin respuesta | Repetir solo la resolución con K y su contexto. El GET histórico aún puede dar 404 |
| 200 CERRADA_SIN_ENVIO | Verificar clave, contexto, acción, flag true y operación. Pago exige pedido idéntico, MXN y total decimal idéntico. Alta exige los tres campos nulos. Solicitar consentimiento explícito para una operación nueva |
| CONSULTAR | Hasta tres consultas por ejecución, separadas por 2 y 4 segundos. Después conservar y ofrecer actualización manual |
| REVISION, INCIERTA, CHALLENGE_PENDIENTE, CREANDO, CONCILIACION o combinación desconocida | Bloquear, consultar y escalar |
| APROBADO | Finalizar solo si coinciden pago y monto, intento APROBADO, pedido CONFIRMADO, reserva APLICADA, FINALIZAR e incertidumbre falsa. Limpiar únicamente el carrito correspondiente |
| RECHAZADO o CANCELADO | Requiere intento concordante, FINALIZAR, incertidumbre falsa, puede_reintentar=true, pedido PENDIENTE y reserva ACTIVA. Volver a verificar capacidades y pedir consentimiento |
| Alta CONFIRMADA | FINALIZAR solo con tarjeta activa válida. Actualizar cartera |
| Alta ELIMINADA | FINALIZAR sin tarjeta. No volver a registrar automáticamente |
| Reserva vencida, cancelación comercial, disputa, pedido confirmado sin correspondencia o datos contradictorios | Bloquear cobro y derivar al responsable |
| Cambio de usuario o perfil, journal corrupto o referencia 3.2.3 sin contexto original | Aislar la entrada. Permitir recuperación histórica con la cuenta original. Nunca completar retrospectivamente con el perfil actual |
| 401 | Autenticarse de nuevo en la misma cuenta. No borrar el journal |
| Otros errores HTTP | Conservar K y seguir el [contrato](FINANCIAL_RECOVERY_CONTRACT_V3.6.3.md) |

```mermaid
sequenceDiagram
    participant U as Cliente
    participant F as Flutter
    participant B as Backend
    F->>B: GET contexto y capacidades
    F->>F: Persistir y verificar K y contexto
    Note over F: Reinicio antes de transmitir
    F->>B: GET recuperación K
    B-->>F: 404
    F->>B: POST resolución K y contexto
    B-->>F: 200 cierre confirmado
    F->>U: Proponer nuevo intento
    U-->>F: Consentimiento
    F->>F: Token nuevo y reemplazo atómico por K2
    F->>B: POST creación K2
```

Validar personalmente SDK-01 y MP-ENV-01 con Android Debug aislado y autorización posterior. Comprobar flavor, origen, application ID, liveMode explícito del ambiente esperado, marca y tipo inequívocos en tarjeta nueva y guardada. Bloquear null o ambigüedad. No registrar datos de captura. Release requiere firma y validación independientes. Capacidades actuales no homologan 3DS. Flutter y Angular permanecieron sin cambios.
