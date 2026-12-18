# Seguridad financiera · Android 3.2.3+12

La sesión proporciona el ID estable del perfil. El paquete Android separa los datos locales de QA y Production. El proveedor financiero depende de la sesión y verifica su vigencia después de operaciones asíncronas. El interceptor compara la generación capturada al preparar la petición con la del almacén antes de leer el JWT y vuelve a verificarla al completar la lectura.

```mermaid
sequenceDiagram
 participant U as Cliente
 participant C as Checkout
 participant P as PurchaseScreen
 participant J as Almacén cifrado
 participant A as Android y SDK
 participant B as FastAPI
 U->>C: Selección y confirmación
 C->>J: purchase.v4, modalidad y clave de compra
 P->>B: Confirmar cotización con la misma clave
 P->>J: Vincular pedido
 P->>B: Consultar seguimiento y capacidades
 P->>A: Clave pública y modo
 A-->>P: Token efímero, marca y tipo
 P->>B: Revalidar capacidades
 P->>J: Registrar UUID y comprobar lectura
 P->>B: POST nativo una sola vez
 P->>B: GET recuperación con UUID original
 alt Aprobación consistente
 P->>J: Actualizar compra, cerrar intento
 else Incertidumbre
 P->>J: Mantener pendiente y bloquear cobro
 end
```

La rama alojada consulta Checkout Pro por pedido y pago. Solo crea una preferencia con consentimiento, capacidad habilitada y referencia previa. El retorno del navegador inicia consulta. SPEI y contra entrega conservan sus rutas comerciales. Los webhooks, firma, deduplicación y aplicación a inventario son responsabilidad del backend. El móvil no acredita mediante enlaces de retorno.

## Límites de confianza

El número y el código de seguridad permanecen en PCI Fields. La Activity comprueba FLAG_SECURE y cancela una recreación. El resultado temporal pasa por Intent y MethodChannel a Dio. No se garantiza borrado físico inmediato de cadenas inmutables. El token se excluye de ambos diarios. El alta requiere una captura independiente y consentimiento. No hay desafío 3DS implementado. No hay certificación PCI DSS.

Los bloqueos de memoria se limitan al isolate de la aplicación. La exclusión entre dispositivos depende del backend. No se han medido ventanas de fallo del almacenamiento Android ante corte de energía. No borrar datos locales para resolver incertidumbre.
