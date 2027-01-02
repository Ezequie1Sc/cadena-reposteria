// API simulada en memoria para punto de venta, caja y reportes. Ningún cobro o movimiento es real.
import { apiAnswer } from './branch-fixture.mjs';
import { createCatalog } from './catalog-fixture.mjs';
import { createCommerce } from './commerce-fixture.mjs';
import { createStaff, staffBranches } from './staff-fixture.mjs';

const cents = (value) => Math.round(Number(value) * 100);
const fixed = (value) => (value / 100).toFixed(2);
const answer = (json, status = 200) => ({ status, json });
const reject = (status, detail) => ({ status, json: { detail } });
const now = () => new Date().toISOString();

export function profile(role) {
  const employee = role === 2;
  return {
    id: role,
    rol_id: role,
    permisos: employee ? ['vender', 'operar_caja'] : [],
    nombre: employee ? 'Lucía' : 'Prueba',
    apellido: 'Local',
    email: employee ? 'caja@example.org' : 'qa@example.org',
    username: null,
    activo: true,
    estado: 'ACTIVO',
    sucursal_id: employee ? 1 : null,
    cliente_id: null,
  };
}
export function session(role) {
  const payload = { sub: role, exp: Math.floor(Date.now() / 1000) + 1800 };
  return {
    access_token: 'test.' + Buffer.from(JSON.stringify(payload)).toString('base64url') + '.test',
    token_type: 'bearer',
    perfil: profile(role),
  };
}

export function createPos(products = createCatalog().lists.productos, { open = true } = {}) {
  const categories = [
    { id: 1, nombre: 'Pasteles' },
    { id: 2, nombre: 'Pan dulce' },
    { id: 3, nombre: 'Galletas' },
  ];
  const stock = new Map(products.map((p, i) => [p.id, [12, 40, 3, 0, 8, 25][i % 6]]));
  const catalog = () =>
    products
      .filter((p) => p.activo && stock.get(p.id) > 0)
      .map((p) => ({ ...p, cantidad: stock.get(p.id) }));
  const customers = [
    { id: 10, nombre: 'Ana Pérez' },
    { id: 11, nombre: 'Mariana Canul Hernández' },
  ];
  const methods = [
    { id: 1, codigo: 'EFECTIVO', nombre: 'Efectivo' },
    { id: 2, codigo: 'TARJETA', nombre: 'Terminal física' },
    { id: 3, codigo: 'SPEI', nombre: 'Transferencia SPEI' },
  ];
  const boxes = [
    { id: 1, nombre: 'Caja principal', sucursal_id: 1 },
    { id: 2, nombre: 'Caja mostrador', sucursal_id: 1 },
  ];
  const shift = (id, fondo, contado, esperado_cierre, hours) => ({
    id,
    caja_id: 1,
    empleado_id: 1,
    sucursal_id: 1,
    fondo,
    apertura: new Date(Date.now() - hours * 3600000).toISOString(),
    cierre: contado === null ? null : new Date(Date.now() - (hours - 8) * 3600000).toISOString(),
    estado: contado === null ? 'ABIERTA' : 'CERRADA',
    contado,
    esperado_cierre,
  });
  const shifts = [
    shift(3, '500.00', '1850.00', '1900.00', 30),
    shift(2, '500.00', '2310.50', '2310.50', 54),
    shift(1, '300.00', '1215.00', '1200.00', 78),
  ];
  const moves = new Map(shifts.map((s) => [s.id, []]));
  const move = (s, tipo, importe, motivo = null) =>
    moves.get(s.id).unshift({
      id: [...moves.values()].flat().length + 1,
      tipo,
      importe,
      motivo,
      fecha: now(),
    });
  const openShift = (fondo, caja_id = 1) => {
    const created = { ...shift(shifts.length + 1, fondo, null, null, 0), caja_id };
    shifts.unshift(created);
    moves.set(created.id, []);
    move(created, 'APERTURA', fondo);
    return created;
  };
  shifts.slice(0, 3).forEach((s) => {
    move(s, 'APERTURA', s.fondo);
    move(s, 'VENTA', '1400.00');
  });
  if (open) {
    const current = openShift('500.00');
    move(current, 'VENTA', '385.00');
    move(current, 'INGRESO', '200.00', 'Fondo adicional para entregar cambio');
    move(current, 'DEVOLUCION', '18.50', 'Producto equivocado');
  }
  const outgoing = ['RETIRO', 'DEVOLUCION'];
  const expected = (s) =>
    fixed(
      moves
        .get(s.id)
        .reduce((n, m) => n + cents(m.importe) * (outgoing.includes(m.tipo) ? -1 : 1), 0),
    );
  const held = [];
  const done = new Map();
  const tickets = [];
  const price = (id) => cents(products.find((p) => p.id === id)?.precio ?? 0);

  function checkout(data) {
    const cart = held.find((c) => c.id === data.carrito_id);
    const basket = data.edicion ?? data.compra ?? cart?.contenido;
    const total = basket.productos.reduce((n, l) => n + price(l.producto_id) * l.cantidad, 0);
    // Una referencia conocida permite ver el rechazo sin tocar ningún proveedor.
    if (data.referencia === 'RECHAZAR')
      return reject(422, 'La terminal rechazó la operación. No se realizó ningún cobro.');
    const cash = data.metodo === 'EFECTIVO';
    for (const l of basket.productos)
      stock.set(l.producto_id, stock.get(l.producto_id) - l.cantidad);
    if (cart) held.splice(held.indexOf(cart), 1);
    const current = shifts.find((s) => s.id === data.sesion_id);
    if (cash) move(current, 'VENTA', fixed(total));
    const method = methods.find((m) => m.codigo === data.metodo);
    const ticket = {
      id: 500 + tickets.length,
      numero_ticket: 'T-' + String(500 + tickets.length).padStart(6, '0'),
      venta: {
        total: fixed(total),
        detalles: basket.productos.map((l) => ({
          producto_id: l.producto_id,
          producto_nombre: products.find((p) => p.id === l.producto_id)?.nombre,
          cantidad: l.cantidad,
          subtotal: fixed(price(l.producto_id) * l.cantidad),
        })),
      },
      pagos: [{ id: 900 + tickets.length, metodo_pago_id: method.id, estado: 'APROBADO' }],
      metodos: Object.fromEntries(methods.map((m) => [m.id, m.nombre])),
      efectivo_recibido: cash ? data.efectivo_recibido : null,
      cambio: cash ? fixed(cents(data.efectivo_recibido) - total) : null,
    };
    tickets.push(ticket);
    return answer(ticket, 201);
  }

  function report(path, query) {
    const limit = Number(query.get('limit') ?? 100);
    const offset = Number(query.get('offset') ?? 0);
    const page = (rows) => answer(rows.slice(offset, offset + limit));
    const scale = query.get('sucursal_id') ? 0.4 : 1;
    const sum = (value) => fixed(Math.round(value * 100 * scale));
    if (path === '/reportes/dashboard')
      return answer({
        zona_horaria: 'UTC',
        ventas_dia: 18,
        ingresos_mes: sum(48250.5),
        pedidos_pendientes: 6,
        alertas_inventario: 3,
        productos_activos: 25,
        clientes_registrados: 148,
        sucursales_activas: 4,
        productos_mas_vendidos: [1, 2, 3, 5, 6].map((id, i) => ({
          producto_id: id,
          cantidad: 42 - i * 7,
          total: sum(16170 - i * 3100.5),
        })),
      });
    if (path === '/reportes/canales') {
      const row = (productos, envios, devoluciones) => ({
        productos: sum(productos),
        envios: sum(envios),
        devoluciones: sum(devoluciones),
        neto: sum(productos + envios - devoluciones),
      });
      return answer({
        FISICA: row(28400, 0, 385),
        DOMICILIO: row(12100.5, 980, 0),
        RECOLECCION: row(7200, 0, 45),
      });
    }
    if (path === '/reportes/ventas') {
      const group = query.get('agrupacion');
      const start = Date.parse(query.get('desde') ?? now());
      const end = Date.parse(query.get('hasta') ?? now());
      const days = Math.max(1, Math.min(90, Math.round((end - start) / 86400000)));
      const count = { dia: days, sucursal: 4, empleado: 3, mes: 1, anio: 1 }[group] ?? 4;
      const total = Array.from({ length: count }, (_, i) => 1480 + ((i * 737) % 1900));
      const period = sum(total.reduce((a, b) => a + b, 0));
      const name = (i) =>
        ['sucursal', 'empleado'].includes(group)
          ? String(i + 1)
          : new Date(start + i * 86400000).toISOString().slice(0, 10) + ' 00:00:00';
      return page(
        total.map((value, i) => ({
          grupo: name(i),
          ventas: 8 + (i % 7),
          total: sum(value),
          total_periodo: period,
        })),
      );
    }
    if (path === '/reportes/productos')
      return page(
        products.map((p, i) => ({
          producto_id: p.id,
          cantidad: 60 - i * 2,
          total: sum((60 - i * 2) * Number(p.precio)),
          total_periodo: sum(86420),
        })),
      );
    if (path === '/reportes/pagos')
      return page(
        methods.map((m, i) => ({
          metodo: m.codigo,
          estado: 'APROBADO',
          sucursal_id: i + 1,
          pagos: 30 - i * 8,
          total: sum(18200.5 - i * 5200),
        })),
      );
    if (path === '/reportes/inventarios')
      return page(
        products.map((p) => ({
          id: p.id,
          producto_id: p.id,
          sucursal_id: 1,
          cantidad: stock.get(p.id),
          stock_minimo: 5,
          updated_at: '2026-11-28T17:00:00Z',
        })),
      );
    if (path === '/reportes/movimientos')
      return page(
        ['ENTRADA', 'SALIDA', 'VENTA', 'AJUSTE', 'TRASPASO']
          .filter((type) => !query.get('tipo') || type === query.get('tipo'))
          .map((tipo, i) => ({
            id: i + 1,
            inventario_id: i + 3,
            tipo,
            cantidad: i % 2 ? -4 : 12,
            motivo: i % 2 ? null : 'Reposición semanal',
            referencia_tipo: tipo === 'VENTA' ? 'VENTA' : null,
            referencia_id: tipo === 'VENTA' ? 12 : null,
            usuario_id: 1,
            created_at: '2026-11-28T17:00:00Z',
          })),
      );
    return null;
  }

  return {
    shifts,
    tickets,
    held,
    /** role procede de la sesión: el empleado solo ve su sucursal y su turno. */
    handle(path, method, query = new URLSearchParams(), data = {}, role = 1, key = '') {
      if (path.startsWith('/reportes/')) return report(path, query);
      if (path === '/pagos/metodos') return answer(methods);
      if (/^\/tickets\/\d+\/imprimir$/.test(path) && role === 2)
        return { status: 200, contentType: 'text/html', body: '<h1>Ticket de prueba</h1>' };
      if (path === '/empleado/bienvenida') return answer({ pendiente: false });
      if (!path.startsWith('/pos/')) return null;
      // La misma clave devuelve la misma operación, como el servidor.
      if (key && done.has(key)) return done.get(key);
      const keep = (reply) => {
        if (key && reply.status < 400) done.set(key, reply);
        return reply;
      };
      const offset = Number(query.get('offset') ?? 0);
      const limit = Number(query.get('limit') ?? 20);
      if (path === '/pos/categorias') return answer(categories);
      if (path === '/pos/catalogo') {
        const text = (query.get('q') ?? '').toLowerCase();
        const kind = Number(query.get('categoria_id'));
        const found = catalog().filter(
          (p) =>
            (p.nombre + ' ' + p.sku).toLowerCase().includes(text) &&
            (!kind || p.categoria_id === kind),
        );
        return answer(found.slice(offset, offset + limit));
      }
      if (path === '/pos/checkout') return keep(checkout(data));
      if (path === '/pos/cajas') {
        if (method === 'GET') return answer(boxes.slice(offset, offset + limit));
        const box = { ...data, id: boxes.length + 1 };
        boxes.push(box);
        return answer(box, 201);
      }
      const current = shifts.find((s) => s.estado === 'ABIERTA') ?? null;
      if (path === '/pos/sesiones/activa') return answer(role === 2 ? current : null);
      if (path === '/pos/sesiones') {
        if (method === 'GET') return answer(shifts.slice(offset, offset + limit));
        return answer(openShift(Number(data.fondo).toFixed(2), data.caja_id), 201);
      }
      const [, sid, rest, cid, action] =
        path.match(/^\/pos\/sesiones\/(\d+)\/(\w+)(?:\/(\d+))?(?:\/(\w+))?$/) ?? [];
      const s = shifts.find((item) => item.id === Number(sid));
      if (!s) return reject(404, 'Sesión de caja no encontrada');
      if (rest === 'arqueo')
        return answer({ sesion_id: s.id, esperado: expected(s), fondo: s.fondo });
      if (rest === 'resumen')
        return answer({
          cobros: 9,
          ventas_brutas: '1785.00',
          devoluciones: '18.50',
          ventas_netas: '1766.50',
        });
      if (rest === 'clientes') {
        const text = (query.get('q') ?? '').toLowerCase();
        return answer(customers.filter((c) => c.nombre.toLowerCase().includes(text)));
      }
      if (rest === 'movimientos') {
        if (method === 'GET') return answer(moves.get(s.id).slice(offset, offset + limit));
        if (data.tipo === 'RETIRO' && cents(data.importe) > cents(expected(s)))
          return reject(409, 'Efectivo insuficiente en caja');
        move(s, data.tipo, Number(data.importe).toFixed(2), data.motivo);
        return keep(answer(moves.get(s.id)[0]));
      }
      if (rest === 'cerrar') {
        const esperado = expected(s);
        const contado = Number(data.contado).toFixed(2);
        Object.assign(s, { estado: 'CERRADA', cierre: now(), contado, esperado_cierre: esperado });
        return answer({
          sesion_id: s.id,
          esperado,
          contado,
          diferencia: fixed(cents(contado) - cents(esperado)),
        });
      }
      const cart = held.find((c) => c.id === Number(cid));
      if (method === 'GET' && !cid) return answer(held.slice(offset, offset + limit));
      if (method === 'POST') {
        if (cart) held.splice(held.indexOf(cart), 1);
        const saved = {
          id: 40 + done.size,
          sesion_id: s.id,
          contenido: data,
          creacion: now(),
          estado: 'EN_ESPERA',
        };
        held.unshift(saved);
        return keep(answer(saved, 201));
      }
      if (!cart) return reject(409, 'Carrito no disponible');
      if (method === 'DELETE') {
        held.splice(held.indexOf(cart), 1);
        return answer({ estado: 'DESCARTADO' });
      }
      return answer({
        ...cart,
        cliente: customers.find((c) => c.id === cart.contenido.cliente_id) ?? null,
        catalogo: catalog(),
        action,
      });
    },
  };
}

export async function openPos(
  page,
  url,
  { role = 2, section = 'pos', theme = 'light', api, pos = createPos() } = {},
) {
  const calls = [];
  const commerce = createCommerce();
  const catalog = createCatalog();
  const staff = createStaff();
  await page.addInitScript((id) => localStorage.setItem('dg-theme', id), theme);
  await page.route('**/api/**', async (route) => {
    const request = route.request();
    const address = new URL(request.url());
    const path = address.pathname.slice(4);
    const method = request.method();
    const body = request.postDataJSON?.() ?? undefined;
    const query = address.searchParams;
    calls.push({ path, method, body, headers: request.headers(), query });
    const reply = (await api?.({ path, method, body, query })) ??
      (path === '/auth/login' ? answer(session(role)) : null) ??
      (path === '/auth/me' ? answer(profile(role)) : null) ??
      pos.handle(path, method, query, body, role, request.headers()['idempotency-key']) ??
      staff.handle(path, method, query, body) ??
      commerce.handle(path, method, query, body) ??
      catalog.handle(path, method, query, body) ??
      answer(apiAnswer(path, method, staffBranches));
    await (reply === 'abort' ? route.abort() : route.fulfill(reply)).catch(() => {});
  });
  const login = async () => {
    await page.goto(url + '/login');
    await page.locator('#email').fill('qa@example.org');
    await page.locator('#password').fill('password-de-prueba');
    await page.getByRole('button', { name: 'Iniciar sesión' }).click();
    await page.waitForURL(role === 2 ? '**/empleado/pos' : '**/admin/dashboard');
  };
  const go = async (name) => {
    const link = page.locator(`a[href$="/${name}"]`).first();
    await link.evaluate((element) => element.click());
    await page.waitForURL('**/' + name);
  };
  await login();
  if (!['pos', 'dashboard'].includes(section)) await go(section);
  return { calls, pos, login, go };
}
