// API simulada en memoria para productos, categorías, clientes e identidad. No usa servidores reales.
import { apiAnswer } from './branch-fixture.mjs';
import { staffBranches } from './staff-fixture.mjs';

const date = '2026-11-20T16:00:00Z';
export function createCatalog() {
  const categorias = [
    ['Pasteles', 'Pasteles enteros para celebraciones, disponibles por pedido o en vitrina.'],
    ['Pan dulce', 'Conchas, orejas y piezas del día.'],
    ['Galletas', null],
    ['Temporada', 'Roscas y pan de muerto.'],
  ].map(([nombre, descripcion], i) => ({ id: i + 1, nombre, descripcion, activo: i !== 3 }));
  const productos = Array.from({ length: 26 }, (_, i) => ({
    id: i + 1,
    sku: 'PROD-' + String(i + 1).padStart(5, '0'),
    nombre:
      [
        'Pastel de tres leches con fresas',
        'Concha de vainilla',
        'Galleta de avena',
        'Rosca de temporada',
      ][i % 4] + (i > 3 ? ' ' + (i + 1) : ''),
    categoria_id: [1, 2, 3, 4][i % 4],
    precio: ['385.00', '18.50', '24.00', '260.00'][i % 4],
    descripcion: i % 2 ? null : 'Preparado el mismo día. Consulta alérgenos en mostrador.',
    codigo_barras: i % 3 ? null : '75012345' + String(i).padStart(5, '0'),
    imagen_url: i === 0 ? '/images/atelier.webp' : null,
    activo: i !== 3,
    created_at: date,
    updated_at: date,
  }));
  const clientes = [
    ['María', 'García', 'maria@example.org', '999 123 4567', '1990-04-12', 7],
    ['Jorge', null, null, '+52 (999) 765-4321', null, null],
    [
      'Guadalupe Concepción',
      'Hernández Villanueva',
      'guadalupe.hernandez@example.org',
      null,
      null,
      null,
    ],
    ['Raúl', 'Poot', null, null, null, null],
  ].map(([nombre, apellido, email, telefono, fecha_nacimiento, usuario_id], i) => ({
    id: i + 1,
    nombre,
    apellido,
    email,
    telefono,
    fecha_nacimiento,
    usuario_id,
    activo: i !== 3,
    created_at: date,
  }));
  let identidad = {
    nombre: 'Repostería de muestra',
    logotipo: null,
    color: '#81533b',
    mensaje: 'Gracias por formar parte de nuestro equipo.',
    firma: 'Dirección general',
    contacto: 'contacto@example.org',
  };
  const lists = { productos, categorias, clientes };
  const answer = (json, status = 200) => ({ status, json });
  const reject = (status, detail) => answer({ detail }, status);
  let image = 100;
  const picture = (raw) => {
    const text = raw.toString('latin1');
    const [, type] = text.match(/filename="[^"]*"\r\nContent-Type: ([\w/]+)\r\n\r\n/) ?? [];
    if (!type) return '/images/atelier.webp';
    const from = text.indexOf('\r\n\r\n', text.indexOf('filename=')) + 4;
    const until = text.indexOf('\r\n' + text.slice(0, text.indexOf('\r\n')), from);
    return (
      `data:${type};base64,` + Buffer.from(text.slice(from, until), 'latin1').toString('base64')
    );
  };
  const addProduct = (data) => {
    if (!categorias.some((c) => c.id === data.categoria_id && c.activo))
      return reject(422, 'Categoría no disponible');
    const id = productos.length + 1;
    const { inventarios, ...fields } = data;
    const product = {
      codigo_barras: null,
      imagen_url: null,
      ...fields,
      id,
      sku: 'PROD-' + String(id).padStart(5, '0'),
      activo: true,
      created_at: date,
      updated_at: date,
    };
    productos.unshift(product);
    return answer(
      {
        producto: { id, sku: product.sku, nombre: product.nombre },
        inventarios: inventarios.map((item, i) => ({
          id: i + 1,
          sucursal_id: item.sucursal_id,
          cantidad: item.existencias_iniciales,
          stock_minimo: item.stock_minimo,
        })),
      },
      201,
    );
  };
  return {
    lists,
    handle(path, method, query = new URLSearchParams(), data = {}) {
      if (path === '/administracion/identidad')
        return answer(method === 'PUT' ? (identidad = data) : identidad);
      if (path === '/administracion/productos') return addProduct(data);
      if (path === '/administracion/productos/con-imagen') {
        const text = data.toString('utf8');
        const reply = addProduct(JSON.parse(text.match(/name="datos"\r\n\r\n([^\r]*)/)[1]));
        if (reply.status !== 201) return reply;
        const product = productos[0];
        product.imagen_url = picture(data);
        Object.assign(reply.json, {
          producto_id: product.id,
          imagen_id: ++image,
          url: product.imagen_url,
        });
        return reply;
      }
      const [, photo, removing] =
        path.match(/^\/administracion\/productos\/(\d+)\/(?:imagen|imagenes\/(\d+))$/) ?? [];
      if (photo) {
        const product = productos.find((p) => p.id === Number(photo));
        product.imagen_url = removing ? null : picture(data);
        return answer(
          removing
            ? { retirada: true }
            : { producto_id: product.id, imagen_id: ++image, url: product.imagen_url },
        );
      }
      const [, name, id, action] =
        path.match(/^\/(productos|categorias|clientes)(?:\/(\d+))?(?:\/(reactivar))?$/) ?? [];
      if (!name) return null;
      const rows = lists[name];
      if (!id && method === 'GET') {
        const text = (query.get('busqueda') ?? '').toLowerCase();
        const active = query.get('solo_activos') === 'true';
        const found = rows.filter(
          (row) =>
            (active ? row.activo : name !== 'clientes' || !row.activo) &&
            (row.nombre + (row.sku ?? '')).toLowerCase().includes(text) &&
            (!query.get('categoria_id') || row.categoria_id === Number(query.get('categoria_id'))),
        );
        const offset = Number(query.get('offset') ?? 0);
        const items = name === 'productos' ? found.slice(offset, offset + 20) : found;
        return answer({ total: found.length, [name === 'clientes' ? 'items' : name]: items });
      }
      const row = rows.find((item) => item.id === Number(id));
      if (id && !row) return reject(404, 'Registro no encontrado');
      if (method === 'GET') return answer(row);
      if (method === 'DELETE') {
        if (name === 'categorias' && productos.some((p) => p.activo && p.categoria_id === row.id))
          return reject(
            409,
            'No se puede desactivar la categoría porque tiene productos activos asociados',
          );
        row.activo = false;
        return { status: 204 };
      }
      if (action) return answer(Object.assign(row, { activo: true }));
      if (name === 'categorias' && rows.some((c) => c !== row && c.nombre === data.nombre))
        return reject(409, 'Ya existe una categoría con este nombre');
      if (name === 'clientes' && data.usuario_id) {
        if (data.usuario_id > 50) return reject(400, 'El usuario asociado no existe.');
        if (rows.some((c) => c !== row && c.usuario_id === data.usuario_id))
          return reject(409, 'El usuario ya está asociado a otro cliente.');
      }
      if (
        name === 'productos' &&
        data.codigo_barras &&
        rows.some((p) => p !== row && p.codigo_barras === data.codigo_barras)
      )
        return reject(409, 'No se pudo actualizar el producto por un conflicto de datos');
      if (row) return answer(Object.assign(row, data));
      const blank =
        name === 'clientes'
          ? {
              apellido: null,
              email: null,
              telefono: null,
              fecha_nacimiento: null,
              usuario_id: null,
            }
          : { descripcion: null };
      const created = { ...blank, ...data, id: rows.length + 1, activo: true, created_at: date };
      rows.push(created);
      return answer(created, 201);
    },
  };
}

export async function openAdmin(
  page,
  url,
  module,
  { theme = 'light', api, catalog = createCatalog() } = {},
) {
  const calls = [];
  await page.addInitScript((id) => localStorage.setItem('dg-theme', id), theme);
  await page.route('**/api/**', async (route) => {
    const request = route.request();
    const address = new URL(request.url());
    const path = address.pathname.slice(4);
    const method = request.method();
    const json = request.headers()['content-type']?.includes('json');
    const body = json ? request.postDataJSON() : (request.postDataBuffer() ?? undefined);
    calls.push({ path, method, body, query: Object.fromEntries(address.searchParams) });
    const reply = (await api?.({ path, method, body, calls })) ??
      catalog.handle(path, method, address.searchParams, body) ?? {
        json: path === '/reportes/canales' ? {} : apiAnswer(path, method, staffBranches),
      };
    await route.fulfill(reply).catch(() => {});
  });
  await page.goto(url + '/login');
  await page.locator('#email').fill('qa@example.org');
  await page.locator('#password').fill('password-de-prueba');
  await page.getByRole('button', { name: 'Iniciar sesión' }).click();
  await page.waitForURL('**/admin/dashboard');
  await page
    .locator(`a[href="/admin/${module}"]`)
    .first()
    .evaluate((element) => element.click());
  await page.waitForURL('**/admin/' + module);
  return { calls, catalog };
}
