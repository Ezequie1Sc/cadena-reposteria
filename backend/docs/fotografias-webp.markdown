## Fotografías en Angular

Con `ADMINISTRACION_HABILITADA=true`, un administrador puede usar `POST /administracion/productos/con-imagen` con los campos multipart `datos` y `archivo`, o `PUT /administracion/productos/{id}/imagen` con `archivo`. Ambas operaciones requieren JWT e `Idempotency-Key`. Angular puede seguir mostrando el campo `url` devuelto por el servidor.

```typescript
const datos = new FormData();
datos.append('archivo', archivoSeleccionado);
http.put<Foto>(`/administracion/productos/${productoId}/imagen`, datos, {
  headers: { Authorization: `Bearer ${jwt}`, 'Idempotency-Key': claveDeLaCarga }
});
```

El navegador genera el boundary de multipart. El archivo admite hasta 5 MiB. Pillow comprueba el formato y la decodificación, acepta imágenes estáticas JPEG, PNG o WebP de hasta 20 millones de píxeles y 16,384 píxeles por lado. El resultado se orienta, conserva la transparencia y cabe en 1920 × 1920. `IMAGE_WEBP_QUALITY` vale 85 por defecto y `IMAGE_OUTPUT_MAX_BYTES` vale 5242880. Cada proceso admite dos conversiones simultáneas. Un 503 por saturación incluye `Retry-After`. Los errores por tamaño, formato y decodificación devuelven 413, 415 y 422, respectivamente.

Storage recibe una clave UUID bajo `catalogo/` y MIME `image/webp`. PostgreSQL registra primero el objeto preparado. La carga remota ocurre fuera de la transacción de sustitución. El cambio de imagen principal y el retiro de la anterior comparten una transacción con bloqueo por producto. Las URLs históricas siguen siendo válidas hasta que el administrador retire o sustituya explícitamente el objeto gestionado. El worker comprueba referencias antes de borrar objetos preparados o retirados vencidos. Tras un fallo de borrado aplaza la revisión diez minutos. Ejecutar el worker forma parte de la operación del servicio.
