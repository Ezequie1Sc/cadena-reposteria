# DulceGestión Mobile 3.0.2+5 · Visual Polish

Android conserva la pantalla nativa borgoña #6D0D1A mientras se restaura la sesión. Se recortaron los márgenes transparentes de la mascota oficial y se centró el dibujo en un lienzo compatible con la máscara de Android 12 y posteriores. Su altura visible de diseño es de 180 dp. La barra de estado usa iconos blancos durante el arranque. El router conserva la decisión de destino y la recuperación de compras pendientes.

El Home aplica una sola área segura alrededor del contenido desplazable. El carrusel conserva las seis fotografías, los títulos, los indicadores interactivos y el avance manual y automático. Una flecha circular con etiqueta accesible abre el catálogo. El título se apoya en un degradado inferior.

## Validaciones

- Las 92 pruebas de Flutter pasaron.
- Las pruebas del Home cubrieron 320 × 568, 812 × 375 y 1024 × 1366, con texto al 200 % y una barra de estado simulada de 32 dp. Comprobaron el acceso a favoritos y notificaciones, la acción del carrusel visible y la ausencia de excepciones de diseño.
- Flutter analyze terminó sin incidencias.
- Flutter generó el APK Android de depuración con build apk --debug --no-pub.
- Los recursos Android usan @color/splash_background.
- Queda pendiente la inspección visual del arranque en frío y del encabezado en un dispositivo físico.

## Corrección del checkout

La tarjeta «Pago no disponible» agrupa el cambio de modalidad, la selección de otra sucursal activa cuando procede y el regreso al carrito. La cotización existente sigue determinando los métodos de pago. Una transición de 160 ms acompaña el cambio de modalidad y respeta la preferencia de movimiento reducido.

La suite completa alcanzó 94 pruebas aprobadas, incluidas las 92 existentes y dos pruebas nuevas de la advertencia en 320 dp con texto al 200 %, en temas claro y oscuro. Las pruebas comprobaron las alternativas según las sucursales activas y la conservación del carrito al cambiar a domicilio.