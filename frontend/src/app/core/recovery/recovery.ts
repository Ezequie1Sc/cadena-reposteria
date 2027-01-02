const entry = /\bmain-[\w-]+\.js\b/;

/** Salida comprensible cuando un módulo no se puede descargar. */
export class Recovery {
  private static dialog?: HTMLDialogElement;

  static async report(retry: () => void) {
    if (await this.outdated())
      this.show(
        'Hay una versión nueva',
        'DulceGestión se actualizó mientras esta página estaba abierta. Actualízala para continuar. Tendrás que iniciar sesión de nuevo.',
        'Actualizar página',
        () => location.reload(),
      );
    else
      this.show(
        'No se pudo abrir esta sección',
        'Comprueba tu conexión a internet e inténtalo de nuevo.',
        'Reintentar',
        // Si vuelve a fallar, el mismo aviso aparece de nuevo.
        retry,
      );
  }

  /** Compara la versión abierta con la que publica el servidor en este momento. */
  private static async outdated() {
    try {
      const response = await fetch(document.baseURI, {
        cache: 'no-store',
        signal: AbortSignal.timeout(6000),
      });
      const latest = response.ok ? entry.exec(await response.text())?.[0] : undefined;
      const current = document.querySelector<HTMLScriptElement>('script[src*="main-"]')?.src;
      return !!latest && !!current && !current.includes(latest);
    } catch {
      return false;
    }
  }

  /** Diálogo nativo: no depende de ningún módulo que también pudiera faltar. */
  private static show(title: string, text: string, label: string, action: () => void) {
    this.dialog?.remove();
    const dialog = (this.dialog = document.createElement('dialog'));
    dialog.style.cssText =
      'width:min(440px,calc(100vw - 32px));margin:auto;padding:26px;color:var(--text);background:var(--surface);border:1px solid var(--border);border-radius:var(--radius-xl);box-shadow:0 0 0 100vmax rgb(24 20 18/55%)';
    dialog.innerHTML =
      '<h2 id="recovery-title" style="margin:0 0 8px;font-size:1.25rem"></h2><p id="recovery-text" style="margin:0;line-height:1.55"></p><div style="display:flex;flex-wrap:wrap;justify-content:flex-end;gap:10px;margin-top:22px"><button type="button" class="btn btn-secondary">Ahora no</button><button type="button" class="btn btn-primary" autofocus></button></div>';
    dialog.setAttribute('role', 'alertdialog');
    dialog.setAttribute('aria-labelledby', 'recovery-title');
    dialog.setAttribute('aria-describedby', 'recovery-text');
    dialog.querySelector('h2')!.textContent = title;
    dialog.querySelector('p')!.textContent = text;
    const [later, main] = dialog.querySelectorAll('button');
    main.textContent = label;
    later.onclick = () => dialog.close();
    main.onclick = () => {
      dialog.close();
      action();
    };
    dialog.onclose = () => dialog.remove();
    document.body.append(dialog);
    dialog.showModal();
  }
}
