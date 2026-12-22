import { Component, DestroyRef, inject, signal } from '@angular/core';
import { DatePipe } from '@angular/common';
import { Api } from '../../core/http/api';
import { DialogService } from '../../shared/services/dialog';
import { Skeleton } from '../../shared/components/feedback/feedback';
import { ReadState, WriteState } from './task-state';

interface Link {
  conectado: boolean;
  configurado: boolean;
  ambiente: 'test';
  vendedor: string | null;
  version: number;
  vence: string | null;
  requiere_renovacion: boolean;
}

const path = '/administracion/mercado-pago';

@Component({
  imports: [Skeleton, DatePipe],
  templateUrl: './mercado-pago.html',
})
export class MercadoPagoPage {
  private api = inject(Api);
  private dialogs = inject(DialogService);
  private destroy = inject(DestroyRef);
  readonly read = new ReadState<Link>();
  readonly work = new WriteState();
  readonly waiting = signal(false);
  private channel?: BroadcastChannel;
  private timeout?: number;
  private popup?: Window;

  constructor() {
    this.destroy.onDestroy(() => this.stop());
    void this.load();
  }

  load() {
    return this.read.load(() => this.api.get<Link>(path));
  }

  private stop() {
    this.channel?.close();
    this.popup?.close();
    this.popup = undefined;
    window.clearTimeout(this.timeout);
    this.waiting.set(false);
  }

  connect() {
    if (this.waiting() || this.work.busy()) return;
    const popup = window.open('about:blank', '_blank', 'popup,width=620,height=760');
    if (!popup) {
      this.work.error.set('Permite las ventanas emergentes para conectar Mercado Pago.');
      return;
    }
    popup.opener = null;
    this.popup = popup;
    void this.work.run(async () => {
      try {
        const result = await this.api.post<{ url: string }>(path + '/autorizar', {});
        if (this.destroy.destroyed) return;
        const url = new URL(result.url);
        const state = url.searchParams.get('state');
        if (url.origin !== 'https://auth.mercadopago.com' || url.pathname !== '/authorization' ||
            url.username || url.password || !state || !/^[A-Za-z0-9_-]{43}$/.test(state) ||
            url.searchParams.get('redirect_uri') !== location.origin + '/mp-callback.html') {
          throw new Error('Revisa la URL de retorno configurada para este panel.');
        }
        this.channel = new BroadcastChannel('dg-mp-' + state);
        this.channel.onmessage = ({ data }) => {
          if (data?.state === state && this.waiting()) this.complete(state, data.code);
        };
        this.waiting.set(true);
        this.timeout = window.setTimeout(() => {
          this.stop();
          this.work.error.set('El permiso venció. Vuelve a iniciar la conexión.');
        }, 600000);
        popup.location.replace(url.href);
      } catch (error) {
        this.stop();
        throw error;
      }
    });
  }

  cancel() {
    this.complete('', null);
  }

  private complete(state: string, code: string | null) {
    const pending = this.channel?.name.slice('dg-mp-'.length);
    this.stop();
    void this.work.run(async () => {
      try {
        const result = await this.api.post<Link>(path + '/callback', { state: state || pending, code });
        if (result.conectado) {
          this.work.success('Mercado Pago conectado', 'Cuenta de prueba vinculada.');
        } else {
          this.work.error.set('Se canceló la autorización. Puedes volver a intentarlo.');
        }
      } finally {
        if (!this.destroy.destroyed) await this.load();
      }
    });
  }

  renew(link: Link) {
    void this.work.run(async () => {
      try {
        await this.api.post<Link>(path + '/renovar', { version: link.version });
        this.work.success('Acceso renovado', 'La cuenta de prueba sigue conectada.');
      } finally {
        if (!this.destroy.destroyed) await this.load();
      }
    });
  }

  async disconnect(link: Link) {
    const ok = await this.dialogs.run(
      'Desconectar Mercado Pago',
      'Se eliminará el acceso local a la cuenta ' + link.vendedor +
        ' para toda la cadena. Para revocar también el permiso, hazlo desde Mercado Pago.',
      async () => {
        await this.api.post<Link>(path + '/desconectar', { version: link.version });
      },
      'Desconectar',
      true,
    );
    if (this.destroy.destroyed) return;
    if (ok) this.work.success('Mercado Pago desconectado', 'Se eliminó el acceso local.');
    await this.load();
  }
}
