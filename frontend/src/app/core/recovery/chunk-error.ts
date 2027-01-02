/** Textos con los que cada navegador informa de un módulo diferido que no pudo cargar. */
const patterns =
  /dynamically imported module|importing a module script failed|not a valid javascript mime type|failed to load module script/i;

export const isChunkError = (error: unknown): boolean =>
  error instanceof Error && patterns.test(error.message);

export const chunkMessage = 'No se pudo abrir esta sección. Actualiza la página para continuar.';
