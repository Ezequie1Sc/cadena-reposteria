// API simulada en memoria para el formulario de sucursal. Ninguna petición llega a un servidor real.
export const savedBranch = {
  id: 1,
  nombre: 'Sucursal Centro',
  codigo: 'CENTRO-01',
  direccion: 'Calle 60 núm. 499, Centro',
  ciudad: 'Mérida',
  estado: 'Yucatán',
  codigo_postal: '97000',
  telefono: '999 123 4567',
  latitud: '20.9674000',
  longitud: '-89.6237000',
  activo: true,
  created_at: '2026-11-20T10:00:00Z',
  updated_at: '2026-11-20T10:00:00Z',
};

export function apiAnswer(path, method, branches = [savedBranch]) {
  const expires = Math.floor(Date.now() / 1000) + 1800;
  const token = Buffer.from(JSON.stringify({ exp: expires })).toString('base64url');
  const answers = {
    '/auth/login': { access_token: 'test.' + token + '.test', token_type: 'bearer' },
    '/auth/me': {
      id: 1,
      rol_id: 1,
      permisos: [],
      nombre: 'Prueba',
      apellido: 'Local',
      email: 'qa@example.org',
      activo: true,
      sucursal_id: null,
      cliente_id: null,
    },
    '/sucursales':
      method === 'GET' ? { sucursales: branches, total: branches.length } : savedBranch,
    '/sucursales/1': savedBranch,
    '/ventas': { ventas: [], total: 0 },
    '/productos': { productos: [], total: 0 },
    '/inventarios': { inventarios: [] },
    '/empleados': { items: [], total: 0 },
    '/categorias': { categorias: [], total: 0 },
    '/administracion/identidad': null,
    '/reportes/dashboard': {
      ventas_dia: 0,
      ingresos_mes: '0',
      pedidos_pendientes: 0,
      alertas_inventario: 0,
      productos_mas_vendidos: [],
      productos_activos: 0,
      clientes_registrados: 0,
      sucursales_activas: 1,
    },
  };
  return path in answers ? answers[path] : [];
}

export async function openBranches(page, url, { theme = 'light', geocoding = true, api } = {}) {
  const calls = [];
  await page.addInitScript((id) => localStorage.setItem('dg-theme', id), theme);
  await page.route('**/config.json', (route) =>
    route.fulfill({
      json: {
        apiBaseUrl: '/api',
        reportTimeZone: 'UTC',
        ...(geocoding
          ? {
              geocoding:
                geocoding === true
                  ? { provider: 'photon', url: 'https://photon.komoot.io/' }
                  : geocoding,
            }
          : {}),
      },
    }),
  );
  await page.route('**/api/**', async (route) => {
    const request = route.request();
    const path = new URL(request.url()).pathname.slice(4);
    if (new URL(request.url()).origin !== url) return route.fallback();
    const method = request.method();
    calls.push({ path, method, body: request.postDataJSON?.() ?? null });
    const custom = await api?.({ path, method, route });
    if (custom === true) return;
    if (custom) return route.fulfill(custom);
    await route.fulfill({ json: apiAnswer(path, method) });
  });
  await page.goto(url + '/login');
  await page.locator('#email').fill('qa@example.org');
  await page.locator('#password').fill('password-de-prueba');
  await page.getByRole('button', { name: 'Iniciar sesión' }).click();
  await page.waitForURL('**/admin/dashboard');
  const link = page.locator('a[href="/admin/branches"]').first();
  await link.evaluate((element) => element.click());
  await page.getByRole('button', { name: 'Nueva sucursal' }).waitFor();
  return calls;
}
