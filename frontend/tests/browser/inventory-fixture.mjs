// API simulada en memoria para inventario y movimientos. No usa servidores reales.
import { apiAnswer } from './branch-fixture.mjs';
import { createCatalog } from './catalog-fixture.mjs';
import { staffBranches } from './staff-fixture.mjs';

export function createInventory(products = createCatalog().lists.productos) {
  const now = () => new Date().toISOString();
  const rows = Array.from({ length: 34 }, (_, i) => ({
    id: i + 1,
    producto_id: (i % 17) + 1,
    sucursal_id: i < 17 ? 1 : 2,
    cantidad: [24, 3, 0, 60, 12][i % 5],
    stock_minimo: [6, 5, 4, 10, 12][i % 5],
    updated_at: '2026-11-20T16:00:00Z',
  }));
  const moves = new Map();
  const log = (row, tipo, cantidad, before, motivo, type = null, reference = null) => {
    const list = moves.get(row.id) ?? [];
    list.unshift({
      id: row.id * 1000 + list.length,
      inventario_id: row.id,
      tipo,
      cantidad,
      cantidad_anterior: before,
      cantidad_nueva: row.cantidad,
      motivo,
      referencia_tipo: type,
      referencia_id: reference,
      usuario_id: 1,
      created_at: now(),
    });
    moves.set(row.id, list);
  };
  for (let i = 0; i < 23; i++) {
    const sale = i % 2 === 1;
    const before = i ? rows[0].cantidad : 18;
    rows[0].cantidad = before + (sale ? -6 : 6);
    log(
      rows[0],
      sale ? 'VENTA' : 'ENTRADA',
      6,
      before,
      ...(sale ? ['Reserva por venta', 'PEDIDO', 80 + i] : [null]),
    );
  }
  const answer = (json, status = 200) => ({ status, json });
  const reject = (status, detail) => answer({ detail }, status);
  const change = (row, value) => Object.assign(row, { cantidad: value, updated_at: now() });
  return {
    rows,
    handle(path, method, query = new URLSearchParams(), data = {}) {
      if (path === '/productos' && method === 'GET' && !query.has('offset')) {
        // Mismo contrato que la API: sin paginación devuelve hasta 50 productos.
        const text = (query.get('busqueda') ?? '').toLowerCase();
        const found = products.filter((p) => (p.nombre + p.sku).toLowerCase().includes(text));
        return answer({ total: found.length, productos: found });
      }
      if (path === '/inventarios' && method === 'GET') {
        const branch = Number(query.get('sucursal_id'));
        const found = rows.filter(
          (row) =>
            (!branch || row.sucursal_id === branch) &&
            (query.get('solo_bajo_stock') !== 'true' || row.cantidad <= row.stock_minimo),
        );
        const offset = Number(query.get('offset'));
        return answer({
          total: found.length,
          inventarios: found.slice(offset, offset + Number(query.get('limit'))),
        });
      }
      if (path === '/inventarios') {
        if (
          rows.some((r) => r.producto_id === data.producto_id && r.sucursal_id === data.sucursal_id)
        )
          return reject(409, 'El inventario ya existe para esta sucursal');
        const row = { ...data, id: rows.length + 1, cantidad: 0, updated_at: now() };
        rows.push(row);
        return answer(row, 201);
      }
      const [, id, history] = path.match(/^\/inventarios\/(\d+)(\/movimientos)?$/) ?? [];
      const [, target] = path.match(/^\/inventario-operativo\/(\d+)\/movimiento$/) ?? [];
      if (!id && !target) return null;
      const row = rows.find((item) => item.id === Number(id ?? target));
      if (!row) return reject(404, 'Inventario no encontrado');
      if (history) {
        const offset = Number(query.get('offset'));
        const movimientos = (moves.get(row.id) ?? []).slice(
          offset,
          offset + Number(query.get('limit')),
        );
        return answer({ total: movimientos.length, movimientos });
      }
      if (id) return answer(method === 'PATCH' ? Object.assign(row, data) : row);
      const before = row.cantidad;
      const { tipo, cantidad, motivo = null } = data;
      if (tipo === 'ajuste') {
        change(row, data.cantidad_final);
        log(row, 'AJUSTE', Math.abs(row.cantidad - before), before, motivo);
      } else if (tipo === 'entrada') {
        change(row, before + cantidad);
        log(row, 'ENTRADA', cantidad, before, motivo);
      } else {
        const other = rows.find(
          (r) => r.producto_id === row.producto_id && r.sucursal_id === data.sucursal_destino_id,
        );
        if (tipo === 'traspaso' && !other)
          return reject(404, 'No existe inventario del producto en la sucursal destino');
        if (before < cantidad) return reject(409, 'Existencias insuficientes');
        change(row, before - cantidad);
        if (tipo === 'salida') log(row, 'SALIDA', cantidad, before, motivo);
        else {
          log(row, 'TRASPASO', cantidad, before, motivo, 'INVENTARIO_DESTINO', other.id);
          const prior = other.cantidad;
          change(other, prior + cantidad);
          log(other, 'TRASPASO', cantidad, prior, motivo, 'INVENTARIO_ORIGEN', row.id);
        }
      }
      return answer({ inventario_id: row.id, tipo, confirmado: true });
    },
  };
}

export async function openInventory(
  page,
  url,
  { theme = 'light', api, inventory = createInventory() } = {},
) {
  const calls = [];
  await page.addInitScript((id) => localStorage.setItem('dg-theme', id), theme);
  await page.route('**/api/**', async (route) => {
    const request = route.request();
    const address = new URL(request.url());
    const path = address.pathname.slice(4);
    const method = request.method();
    const body = request.postDataJSON?.() ?? undefined;
    calls.push({ path, method, body, headers: request.headers(), query: address.searchParams });
    const reply = (await api?.({ path, method, body })) ??
      inventory.handle(path, method, address.searchParams, body) ?? {
        json: path === '/reportes/canales' ? {} : apiAnswer(path, method, staffBranches),
      };
    await (reply === 'abort' ? route.abort() : route.fulfill(reply)).catch(() => {});
  });
  await page.goto(url + '/login');
  await page.locator('#email').fill('qa@example.org');
  await page.locator('#password').fill('password-de-prueba');
  await page.getByRole('button', { name: 'Iniciar sesión' }).click();
  await page.waitForURL('**/admin/dashboard');
  await page
    .locator('a[href="/admin/inventory"]')
    .first()
    .evaluate((element) => element.click());
  await page.waitForURL('**/admin/inventory');
  return { calls, inventory };
}
