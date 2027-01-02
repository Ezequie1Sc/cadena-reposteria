import { HttpErrorResponse } from '@angular/common/http';
import type { Api } from '../../../../core/http/api';
import type { CatalogRecord, Scalar } from '../definitions';

type Body = Record<string, Scalar>;
const attempts = 5;

/** Siguiente consecutivo. No reutiliza huecos: un código retirado puede estar en documentos. */
export function nextCode(codes: readonly string[], after = 0) {
  const used = codes.map((code) => Number(/^SUC-(\d{1,9})$/i.exec(code.trim())?.[1] ?? 0));
  return 'SUC-' + String(Math.max(after, ...used) + 1).padStart(3, '0');
}

/**
 * Registra sucursales con un código asignado por el sistema. La base de datos garantiza que no se
 * repita: si otra persona ocupó el número antes, se vuelve a consultar y se intenta con el siguiente.
 */
export class BranchRegistry {
  /** Envío sin respuesta: la sucursal pudo quedar registrada. */
  private unsure: Body | null = null;
  constructor(private readonly api: Api) {}

  async create(data: Body): Promise<void> {
    let rows = await this.list();
    const lost = this.unsure;
    this.unsure = null;
    if (
      lost &&
      rows.some((row) => same(row, lost) && same(row, { ...data, codigo: lost['codigo'] }))
    )
      return;
    let last = 0;
    for (let attempt = 1; ; attempt++) {
      const codigo = nextCode(
        rows.map((row) => String(row['codigo'])),
        last,
      );
      const body = { ...data, codigo };
      try {
        await this.api.post<CatalogRecord>('/sucursales', body);
        return;
      } catch (error) {
        const status = error instanceof HttpErrorResponse ? error.status : 0;
        if (!status || status >= 500) this.unsure = body;
        if (status !== 409) throw error;
        rows = await this.list();
        // Un 409 solo se reintenta si el código enviado está realmente ocupado.
        if (!named(error) && !rows.some((row) => row['codigo'] === codigo)) throw error;
        if (attempt === attempts)
          throw new Error(
            'Se están registrando varias sucursales a la vez. Espera un momento e inténtalo de nuevo.',
          );
        last = Number(codigo.slice(4));
        await new Promise((ready) => setTimeout(ready, Math.random() * 150));
      }
    }
  }

  /** Incluye las inactivas: conservan su código. El servicio responde la lista completa. */
  private async list() {
    const query = { solo_activos: false };
    return (await this.api.get<{ sucursales: CatalogRecord[] }>('/sucursales', query)).sucursales;
  }
}

const named = (error: unknown) =>
  error instanceof HttpErrorResponse && /c[oó]digo/i.test(String(error.error?.detail));
const same = (row: CatalogRecord, body: Body) =>
  ['codigo', 'nombre', 'direccion', 'ciudad', 'estado'].every((key) => row[key] === body[key]);
