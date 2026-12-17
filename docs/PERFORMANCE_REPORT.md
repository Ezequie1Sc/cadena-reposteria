# Reporte de Rendimiento

## Optimizaciones implementadas
- **Imágenes**: Activos editoriales locales optimizados en **WebP**; imágenes remotas con `CachedNetworkImage` y `memCacheWidth` acotado (`600 px` en tarjetas, `1080 px` en galería).
- **Listas y cuadrículas**: `GridView.builder`, `ListView.separated` y `SliverGrid` con carga diferida.
- **Búsqueda eficiente**: Debounce de `350 ms` y soporte de `CancelToken` en `CatalogRepository`.
- **Reconstrucciones acotadas**: Constructores `const`, `ref.watch(cartProvider.select((c) => c.totalUnits))` en la barra de navegación.
- **Ciclo de vida**: Todos los `TextEditingController`, `PageController`, `AnimationController`, `Timer` y `StreamSubscription` se liberan en `dispose()`.

> **Nota de medición**: No se inventan métricas de FPS, memoria ni tiempos de arranque. Las mediciones reales deberán ejecutarse localmente en modo `--profile` o `--release` sobre un dispositivo Android de gama media.
