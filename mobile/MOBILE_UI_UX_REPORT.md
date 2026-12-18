# Reporte de Rediseño UI/UX — DulceGestión Mobile V3.1.0

## 1. Pantallas Transaccionales de Pago (Sin Mascota)
A partir de las capturas reales en Android (`image_7f0141.png`, `image_7f0149.png`), se eliminó por completo la mascota de todas las pantallas de pago (`PaymentVisual` / `PurchaseScreen`) para transmitir claridad financiera y confianza transaccional:

- **Preparando tu pago / Verificando el pago**: Icono de tarjeta (`LucideIcons.creditCard`) rodeado de anillos concéntricos animados (`_ConcentricPulsePainter`), barra de progreso delgada y resumen de monto/folio cuando está disponible.
- **¡Pago exitoso!**: Expansión circular verde (`#16A34A` / `#15803D`), anillos concéntricos sutiles, check blanco dibujado progresivamente (`_ApprovedCheckPainter`) con escala suave, `HapticFeedback.mediumImpact()`, monto real en MXN y folio del pedido. Botón primario blanco de alto contraste («Ver mi pedido») y secundario («Volver al inicio»).
- **Pago pendiente / Pago sin confirmar / No pudimos abrir Mercado Pago / Pago rechazado / Pago cancelado / El pago ha vencido**: Cada estado cuenta con su propio icono, color semántico sobrio y jerarquía clara de botones (`FilledButton` → `OutlinedButton` → `TextButton`), eliminando los grandes vacíos verticales y los 3 botones planos equivalentes de V3.0.2.

## 2. Detalle del Producto (`ProductDetailScreen`)
Corrigiendo los problemas observados en `image_7f01a1.jpg`:
- **Galería equilibrada con zoom**: Altura acotada (`34%` de pantalla, entre `210` y `320` dp), botón de favorito integrado, botón «Ampliar» y visor a pantalla completa con `InteractiveViewer` (1.0x–3.5x).
- **Jerarquía comercial renovada**: Categoría (cuando existe) → Nombre del producto → Precio MXN + indicador de disponibilidad → Descripción → Selector compacto de cantidad respetando existencias → Referencia SKU discreta al pie (`Referencia: PROD-00012`).
- **Anomalía de datos documentada**: En `image_7f01a1.jpg`, el producto «Flan» (`PROD-00012`) muestra una captura de una postal de San Francisco de Campeche porque esa URL proviene de los datos de prueba del backend. La app respeta fielmente la imagen real del servidor sin sustituirla silenciosamente (ver `KNOWN_LIMITATIONS.md`).

## 3. Seguimiento de Pedido (`OrderDetailScreen`)
Corrigiendo los problemas observados en `image_7f0167.jpg`:
- **Folio abreviado sin cortes rotos**: `PED-D3343037D8A24B24BD0F82BB0724` se muestra en una sola línea como `PED-D334…0724`, acompañado de icono para **ver folio completo** en un diálogo seleccionable y botón de **copia rápida**.
- **Línea de tiempo con iconos**: `OrderTimeline` incorpora nodos circulares con iconos semánticos por estado y conectores limpios.
- **Tarjetas elevadas**: Separación visual nítida entre resumen del pedido, línea de tiempo, productos (con pastilla de cantidad `×N`) y resumen financiero.

## 4. Victorias de V3.0.2 Preservadas
- Splash único borgoña `#6D0D1A` (`@color/splash_background`), Home editorial intacto con 6 banners y botón circular, y tipografías locales `Baloo 2` + `Poppins`.
