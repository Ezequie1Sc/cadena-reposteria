import { Injectable, inject } from '@angular/core';
import { NavigationError, PreloadingStrategy, Route, Router } from '@angular/router';
import { EMPTY, Observable, catchError } from 'rxjs';
import { isChunkError } from './chunk-error';

/**
 * Cada despliegue publica archivos con nombres nuevos y retira los anteriores. Descargar los
 * módulos del panel al abrir la página evita que una pestaña los pida cuando ya no existen.
 */
@Injectable({ providedIn: 'root' })
export class PanelPreloading implements PreloadingStrategy {
  preload(_: Route, load: () => Observable<unknown>): Observable<unknown> {
    const network = (navigator as { connection?: { saveData?: boolean } }).connection;
    // Quien vuelve de un pago no usa el panel: no se gastan sus datos.
    if (network?.saveData || location.pathname.startsWith('/pago')) return EMPTY;
    return load().pipe(catchError(() => EMPTY));
  }
}

// Se pide al arrancar, junto con la versión abierta: cuando haga falta ya está en memoria.
const recovery = import('./recovery');
recovery.catch(() => undefined);

export function recoverNavigation(event: NavigationError) {
  if (!isChunkError(event.error)) return;
  // El detalle técnico queda para diagnóstico, no en pantalla.
  console.error('No se pudo cargar un módulo de ' + event.url, event.error);
  const router = inject(Router);
  recovery
    .then(({ Recovery }) =>
      Recovery.report(() => void router.navigateByUrl(event.url).catch(() => undefined)),
    )
    .catch(() => undefined);
}
