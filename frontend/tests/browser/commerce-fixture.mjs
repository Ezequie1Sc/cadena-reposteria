// API simulada en memoria para comercio. Ningún pago, cancelación o reembolso es real.
import { apiAnswer } from './branch-fixture.mjs';
import { createCatalog } from './catalog-fixture.mjs';
import { staffBranches } from './staff-fixture.mjs';

const tax = {
  tipo_persona: 'FISICA',
  rfc: 'SOLA900101AB1',
  razon_social: 'Andrea Solís Pérez',
  regimen_fiscal: '616',
  codigo_postal_fiscal: '97000',
  direccion_fiscal: 'Calle 60 número 200, Centro, Mérida, Yucatán',
  uso_cfdi: 'G03',
  email_fiscal: 'facturas@example.org',
};

export function createCommerce(products = createCatalog().lists.productos) {
  const now = () => new Date().toISOString();
  const day = (i) => new Date(Date.UTC(2026, 10, 28, 17) - i * 7200000).toISOString();
  const code = (prefix, id) => prefix + '-' + String(id).padStart(6, '0');
  const later = '2099-01-01T12:00:00Z';
  const history = new Map();
  const log = (kind, row, anterior = null, motivo = null) => {
    const key = kind + row.id;
    history.set(key, [
      {
        id: Math.random(),
        estado: row.estado,
        anterior,
        motivo,
        usuario_id: anterior ? 1 : null,
        created_at: now(),
      },
      ...(history.get(key) ?? []),
    ]);
  };
  const lines = (i) =>
    [0, 1].map((n) => ({
      producto_id: n + 1,
      producto_nombre: products[n].nombre,
      producto_sku: products[n].sku,
      cantidad: n + 1,
      precio_unitario: n ? '120.00' : '480.50',
      descuento: n && i % 2 ? '20.00' : '0.00',
      subtotal: n ? (i % 2 ? '220.00' : '240.00') : '480.50',
    }));
  const money = (i) => ({
    subtotal: '720.50',
    descuento: i % 2 ? '20.00' : '0.00',
    total: i % 2 ? '700.50' : '720.50',
  });
  const ventas = Array.from({ length: 23 }, (_, i) => ({
    id: i + 1,
    numero_venta: code('V', i + 1),
    fecha: day(i),
    estado: ['PENDIENTE', 'CONFIRMADA', 'CANCELADA', 'CONFIRMADA'][i % 4],
    tipo: i % 4 === 3 ? 'FISICA' : 'EN_LINEA',
    sucursal_id: (i % 3) + 1,
    empleado_id: 1,
    cliente_id: i % 4 === 3 ? null : 10 + i,
    vence_at: i % 4 === 3 ? null : later,
    ...money(i),
    detalles: lines(i),
    pagos: [],
  }));
  const pedidos = ['PENDIENTE', 'CONFIRMADO', 'PREPARANDO', 'LISTO', 'ENTREGADO', 'CANCELADO'].map(
    (estado, i) => ({
      id: i + 1,
      numero_pedido: code('PED', i + 1),
      fecha_pedido: day(i),
      estado,
      sucursal_id: 1,
      cliente_id: 10 + i,
      direccion_entrega: 'Calle 21 número 104, Altabrisa, Mérida',
      notas: i ? null : 'Escribir «Felicidades» con crema.',
      ...money(i),
      detalles: lines(i),
    }),
  );
  const methods = [
    { id: 1, codigo: 'EFECTIVO', nombre: 'Efectivo' },
    { id: 2, codigo: 'TARJETA', nombre: 'Terminal física' },
    { id: 3, codigo: 'SPEI', nombre: 'Transferencia SPEI' },
  ];
  const pagos = [
    'PENDIENTE',
    'APROBADO',
    'EN_PROCESO',
    'RECHAZADO',
    'REEMBOLSADO',
    'VENCIDO',
    'CANCELADO',
  ].map((estado, i) => ({
    id: i + 1,
    venta_id: i + 1,
    pedido_id: null,
    estado,
    monto: money(i).total,
    moneda: 'MXN',
    metodo_pago_id: (i % 3) + 1,
    proveedor: i === 2 ? 'MERCADO_PAGO' : 'INTERNO',
    referencia: i ? 'REF-00' + i : null,
    created_at: day(i),
    paid_at: estado === 'APROBADO' ? day(0) : null,
    confirmado_por: estado === 'APROBADO' ? 1 : null,
  }));
  const ticketOf = (sale) => ({
    id: sale.id,
    numero_ticket: code('T', sale.id),
    fecha_emision: sale.fecha,
    sucursal_nombre: 'Sucursal Centro',
    pagado: sale.estado === 'CONFIRMADA',
    venta: sale,
    pagos: pagos.filter((payment) => payment.venta_id === sale.id),
    metodos: Object.fromEntries(methods.map((m) => [m.id, m.nombre])),
    aviso: 'Comprobante comercial sin validez fiscal.',
  });
  const facturas = ['PENDIENTE', 'EMITIDA', 'CANCELADA'].map((estado, i) => ({
    id: i + 1,
    venta_id: i + 2,
    cliente_id: 11 + i,
    ...tax,
    estado,
    created_at: day(i),
    aviso_enviado: estado === 'EMITIDA' ? false : null,
    ...(estado === 'EMITIDA'
      ? {
          uuid: '123e4567-e89b-42d3-a456-426614174000',
          proveedor: 'Proveedor fiscal',
          referencia_proveedor: 'CFDI-2211',
          fecha_emision: day(0),
        }
      : {}),
  }));
  const lists = { ventas, pedidos, pagos, tickets: ventas.slice(1, 5).map(ticketOf), facturas };
  for (const [kind, rows] of Object.entries(lists))
    if (kind !== 'tickets') rows.forEach((row) => log(kind, row));
  const refunds = [
    { id: 1, importe: '120.00', motivo: 'Producto equivocado', sesion_id: 2, venta: 8 },
  ];
  const tracking = [
    ['RECIBIDO', 'DOMICILIO', 'CONTRA_ENTREGA', 'PENDIENTE'],
    ['ENTREGADO', 'DOMICILIO', 'CONTRA_ENTREGA', 'PENDIENTE'],
    ['LISTO_PARA_RECOGER', 'SUCURSAL', 'MERCADO_PAGO', 'APROBADO'],
  ].map(([estado, modalidad, metodo, estado_pago], i) => ({
    pedido_id: i + 1,
    folio: code('PED', i + 1),
    estado,
    modalidad,
    metodo,
    estado_pago,
    total: '740.50',
    envio: i < 2 ? '40.00' : '0.00',
    cambio: null,
    ticket_id: i + 2,
    productos: lines(i).map((l) => ({
      producto_id: l.producto_id,
      nombre: l.producto_nombre,
      cantidad: l.cantidad,
    })),
    historial: [
      { estado: 'RECIBIDO', created_at: day(3) },
      { estado, created_at: day(1) },
    ],
    domicilio:
      i < 2
        ? {
            destinatario: 'Andrea Solís',
            telefono: '9990000000',
            calle: 'Calle 21',
            exterior: '104',
            colonia: 'Altabrisa',
            municipio: 'Mérida',
            codigo_postal: '97130',
            referencias: 'Portón blanco, frente al parque.',
          }
        : null,
  }));
  const events = [
    {
      pago_id: 3,
      pago_externo: 'ORD-88213',
      version: day(2),
      estado: 'processing',
      resultado: 'PENDIENTE',
      moneda: 'MXN',
      monto: '720.50',
      reembolsado: '0.00',
      resolucion: null,
    },
  ];
  const answer = (json, status = 200) => ({ status, json });
  const reject = (status, detail) => answer({ detail }, status);
  const move = (kind, row, estado, motivo) => {
    const before = row.estado;
    row.estado = estado;
    log(kind, row, before, motivo);
    return answer({ ...row });
  };
  return {
    lists,
    refunds,
    tracking,
    handle(path, method, query = new URLSearchParams(), data = {}) {
      const get = method === 'GET';
      if (path === '/productos' && get && !query.has('offset'))
        return answer({ total: products.length, productos: products.slice(0, 50) });
      if (path === '/pagos/metodos') return answer(methods);
      if (path.endsWith('/mercado-pago/eventos')) return answer(events);
      if (path === '/ventas/expirar') return answer({ ventas_canceladas: [] });
      const [, number] = path.match(/^\/pedidos\/numero\/(.+)$/) ?? [];
      if (number) {
        const order = pedidos.find((o) => o.numero_pedido === decodeURIComponent(number));
        return order ? answer(order) : reject(404, 'Pedido no encontrado');
      }
      const [, sold] = path.match(/^\/pos\/ventas\/(\d+)\/devoluciones$/) ?? [];
      if (sold) {
        if (get) return answer(refunds.filter((r) => r.venta === Number(sold)));
        if (data.sesion_id === 9) return reject(409, 'Caja cerrada');
        refunds.push({
          id: refunds.length + 1,
          importe: '120.00',
          motivo: data.motivo,
          sesion_id: data.sesion_id,
          venta: Number(sold),
        });
        return answer(refunds.at(-1), 201);
      }
      const [, ticketed] = path.match(/^\/tickets\/venta\/(\d+)$/) ?? [];
      if (ticketed) {
        const ticket = ticketOf(ventas.find((sale) => sale.id === Number(ticketed)));
        if (!lists.tickets.some((t) => t.id === ticket.id)) lists.tickets.push(ticket);
        return answer(ticket);
      }
      if (/^\/tickets\/\d+\/imprimir$/.test(path))
        return {
          status: 200,
          contentType: 'text/html',
          body: '<h1>Ticket de prueba</h1><table><tr><td>Sin validez</td></tr></table>',
        };
      const [, followed] = path.match(/^\/movil\/pedidos\/(\d+)$/) ?? [];
      if (followed) {
        const order = tracking.find((o) => o.pedido_id === Number(followed));
        return order ? answer(order) : reject(404, 'Pedido no encontrado');
      }
      if (path === '/reparto/asignadas') return answer(tracking);
      const [, operated, action] =
        path.match(/^\/(?:operacion\/pedidos|reparto\/asignadas)\/(\d+)\/(\w+)/) ?? [];
      if (operated) {
        const order = tracking.find((o) => o.pedido_id === Number(operated));
        if (action === 'repartidor' && data.empleado_id === 99)
          return reject(409, 'Repartidor no disponible');
        if (action === 'conciliar') order.estado_pago = 'APROBADO';
        if (action === 'estado') {
          order.estado = data.estado;
          order.historial.push({ estado: data.estado, created_at: now() });
        }
        return answer({ estado: order.estado });
      }
      const [, kind, id, rest] = path.match(/^\/(\w+)(?:\/(\d+))?(?:\/(\w+))?$/) ?? [];
      const rows = lists[kind];
      if (!rows) return null;
      if (!id && get) {
        const found = rows.filter(
          (row) =>
            (!query.get('estado') || row.estado === query.get('estado')) &&
            (!query.get('sucursal_id') || row.sucursal_id === Number(query.get('sucursal_id'))),
        );
        const offset = Number(query.get('offset'));
        const shown = found.slice(offset, offset + Number(query.get('limit')));
        return answer(
          ['facturas', 'tickets'].includes(kind) ? shown : { total: found.length, [kind]: shown },
        );
      }
      if (!id) {
        if (data.cliente_id === 404) return reject(404, 'Cliente no encontrado');
        const base = { ...data, id: rows.length + 1, estado: 'PENDIENTE', created_at: now() };
        if (kind === 'pagos')
          Object.assign(base, {
            moneda: 'MXN',
            proveedor: 'INTERNO',
            metodo_pago_id: methods.find((m) => m.codigo === data.metodo)?.id,
          });
        if (kind === 'pedidos')
          Object.assign(base, money(0), {
            numero_pedido: code('PED', rows.length + 1),
            fecha_pedido: now(),
            detalles: lines(0),
          });
        rows.push(base);
        log(kind, base);
        return answer(base, 201);
      }
      const row = rows.find((item) => item.id === Number(id));
      if (!row) return reject(404, 'Registro no encontrado');
      if (rest === 'historial')
        return answer(Number(query.get('offset')) ? [] : (history.get(kind + id) ?? []));
      if (rest === 'notificar') return answer(Object.assign(row, { aviso_enviado: true }));
      if (rest === 'cancelar') return move(kind, row, 'CANCELADA', data.motivo);
      if (rest === 'estado') {
        if (data.estado === 'EMITIDA') {
          const { uuid, proveedor, referencia_proveedor, fecha_emision } = data;
          Object.assign(row, { uuid, proveedor, referencia_proveedor, fecha_emision });
          row.aviso_enviado = true;
        }
        if (data.estado === 'APROBADO') row.paid_at = now();
        return move(kind, row, data.estado, data.motivo);
      }
      return answer({ ...row });
    },
  };
}

export async function openCommerce(
  page,
  url,
  { section = 'sales', theme = 'light', api, commerce = createCommerce() } = {},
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
      commerce.handle(path, method, address.searchParams, body) ?? {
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
    .locator(`a[href="/admin/${section}"]`)
    .first()
    .evaluate((element) => element.click());
  await page.waitForURL('**/admin/' + section);
  return { calls, commerce };
}
