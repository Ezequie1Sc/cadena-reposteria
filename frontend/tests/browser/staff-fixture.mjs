// API simulada en memoria para empleados y administradores. Ninguna petición llega a un servidor real.
import { randomBytes } from 'node:crypto';
import { apiAnswer, savedBranch } from './branch-fixture.mjs';

export const staffBranches = [
  savedBranch,
  { ...savedBranch, id: 2, nombre: 'Sucursal Norte', codigo: 'NORTE-01' },
  { ...savedBranch, id: 3, nombre: 'Sucursal Altabrisa', codigo: 'ALTABRISA-01' },
];
const people = [
  ['Ana', 'López', 'ACTIVO', 'Cajera', 1, ['vender', 'operar_caja']],
  ['Luis', 'Hernández', 'PENDIENTE_ACTIVACION', 'Repartidor', 2, ['repartir']],
  ['María José', 'Gómez', 'SUSPENDIDO', 'Encargada de turno', 1, ['vender', 'gestionar_pedidos']],
  ['Carlos', 'Pech', 'BAJA', 'Panadero', 3, []],
  // La sucursal 9 no está habilitada y por eso no aparece en la lista de opciones.
  ['Sofía', 'Canul', 'ACTIVO', 'Vendedora', 9, ['vender']],
];
const slug = (text) =>
  text
    .normalize('NFD')
    .replace(/[^a-zA-Z]/g, '')
    .toLowerCase();

export function createStaff(extra = 24) {
  const employees = [
    ...people,
    ...Array.from({ length: extra }, (_, i) => [
      ['Elena', 'Jorge', 'Patricia', 'Miguel'][i % 4],
      ['Chan', 'Dzul', 'Euán', 'Poot', 'Tun'][i % 5],
      'ACTIVO',
      ['Cajero', 'Vendedora', 'Repartidor'][i % 3],
      (i % 3) + 1,
      ['vender'],
    ]),
  ].map(([nombre, apellido, estado, puesto, sucursal_id, permisos], i) => ({
    usuario_id: 101 + i,
    empleado_id: 11 + i,
    numero_empleado: 'EMP-' + String(11 + i).padStart(5, '0'),
    rol: 'EMPLEADO',
    username: slug(nombre) + '.' + slug(apellido) + (i < 5 ? '' : i),
    nombre,
    apellido,
    estado,
    email: i % 3 ? null : slug(nombre) + i + '@example.org',
    telefono: i % 2 ? null : '999 123 45' + String(i).padStart(2, '0'),
    puesto,
    sucursal_id,
    permisos,
  }));
  const admin = (usuario_id, nombre, apellido, estado, username) => ({
    usuario_id,
    empleado_id: null,
    numero_empleado: null,
    rol: 'ADMINISTRADOR',
    username,
    nombre,
    apellido,
    estado,
    email: username ? null : 'direccion@example.org',
    telefono: null,
    puesto: null,
    sucursal_id: null,
    permisos: [],
  });
  const groups = {
    empleados: employees,
    administradores: [
      admin(1, 'Prueba', 'Local', 'ACTIVO', 'prueba.local'),
      admin(2, 'Daniela', 'Ruiz', 'ACTIVO', 'daniela.ruiz'),
      admin(3, 'Roberto', 'Maldonado', 'PENDIENTE_ACTIVACION', 'roberto.m'),
      admin(4, 'Teresa', 'Aguilar', 'SUSPENDIDO', null),
    ],
  };
  const answer = (json, status = 200) => ({ status, json });
  const reject = (status, detail) => answer({ detail }, status);
  const code = (hours) => ({
    codigo: randomBytes(16).toString('hex').toUpperCase().match(/.{4}/g).join('-'),
    expira_en: new Date(Date.now() + hours * 3600000).toISOString(),
  });
  const taken = (data, self) =>
    Object.values(groups)
      .flat()
      .some(
        (a) =>
          a !== self &&
          ((data.username && a.username === data.username.toLowerCase()) ||
            (data.email && a.email === data.email)),
      );
  const conflict = () =>
    reject(409, 'La identidad o asignación entra en conflicto con un registro existente');

  return {
    groups,
    /** Devuelve null si la ruta no pertenece a estos módulos. */
    handle(path, method, query = new URLSearchParams(), data = {}) {
      const [, name, id, action] =
        path.match(/^\/(empleados|administradores)(?:\/(\d+))?(?:\/([\w-]+))?$/) ?? [];
      if (!name) return null;
      const employee = name === 'empleados';
      const list = groups[name];
      if (!id && method === 'GET') {
        const text = (query.get('busqueda') ?? '').toLowerCase();
        const items = list.filter(
          (a) =>
            [a.nombre, a.apellido, a.username, a.email, a.numero_empleado].some((value) =>
              value?.toLowerCase().includes(text),
            ) &&
            (!query.get('estado') || a.estado === query.get('estado')) &&
            (!query.get('sucursal_id') || a.sucursal_id === Number(query.get('sucursal_id'))),
        );
        const offset = Number(query.get('offset') ?? 0);
        return answer({ total: items.length, items: items.slice(offset, offset + 20) });
      }
      const enabled = staffBranches.some((branch) => branch.id === data.sucursal_id);
      if (!id) {
        if (employee && !enabled) return reject(422, 'Se requiere una sucursal habilitada');
        if (taken(data)) return conflict();
        const number = list.length + 11;
        const created = {
          ...admin(200 + number, '', '', 'PENDIENTE_ACTIVACION', ''),
          ...data,
          username: data.username.toLowerCase(),
          ...(employee
            ? {
                rol: 'EMPLEADO',
                empleado_id: number,
                numero_empleado: 'EMP-' + String(number).padStart(5, '0'),
              }
            : {}),
        };
        list.push(created);
        return answer({ ...created, activacion: code(48) }, 201);
      }
      const account = list.find((a) => Number(id) === (employee ? a.empleado_id : a.usuario_id));
      if (!account) return reject(404, 'Cuenta no encontrada');
      if (method === 'GET') return answer(account);
      if (account.estado === 'BAJA') return reject(409, 'Empleado dado de baja');
      if (method === 'PATCH') {
        if (employee && !enabled) return reject(422, 'Se requiere una sucursal habilitada');
        // Ana tiene un turno abierto: cambiar su sucursal o quitarle permisos se rechaza.
        if (
          account.empleado_id === 11 &&
          (data.sucursal_id !== account.sucursal_id ||
            account.permisos.some((key) => !data.permisos.includes(key)))
        )
          return reject(409, 'Cierra el turno antes del cambio');
        if (!data.email && !account.username)
          return reject(422, 'La cuenta requiere un identificador de acceso');
        if (taken(data, account)) return conflict();
        return answer(Object.assign(account, data));
      }
      if (['suspender', 'baja'].includes(action) && account.empleado_id === 11)
        return reject(409, 'Cierra el turno antes del cambio');
      if (action === 'codigo-activacion') return answer({ ...account, activacion: code(48) });
      if (action === 'restablecer-acceso')
        return answer({ ...account, restablecimiento: code(0.5) });
      const next = { suspender: 'SUSPENDIDO', reactivar: 'ACTIVO', baja: 'BAJA' }[action];
      if (next) account.estado = next;
      return answer(account);
    },
  };
}

export async function openStaff(
  page,
  url,
  { module = 'employees', theme = 'light', api, staff = createStaff() } = {},
) {
  const calls = [];
  await page.addInitScript((id) => localStorage.setItem('dg-theme', id), theme);
  await page.route('**/api/**', async (route) => {
    const request = route.request();
    const address = new URL(request.url());
    const path = address.pathname.slice(4);
    const method = request.method();
    const body = request.postDataJSON?.() ?? undefined;
    calls.push({ path, method, body, query: Object.fromEntries(address.searchParams) });
    const reply =
      (await api?.({ path, method, body, calls })) ??
      staff.handle(path, method, address.searchParams, body) ?? {
        json: apiAnswer(path, method, staffBranches),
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
  await page.getByRole('button', { name: /^Registrar (empleado|administrador)$/ }).waitFor();
  return { calls, staff };
}
