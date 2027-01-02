// Revisión visual con una API en memoria. No se conecta al backend ni guarda datos.
// Uso: npm run build && npm run preview. Cualquier correo y contraseña inician sesión.
// Un correo que contenga «caja» entra como empleado; los demás, como administrador.
import { createServer } from 'node:http';
import { apiAnswer } from './branch-fixture.mjs';
import { createCatalog } from './catalog-fixture.mjs';
import { createCommerce } from './commerce-fixture.mjs';
import { createPos, profile, session } from './pos-fixture.mjs';
import { createInventory } from './inventory-fixture.mjs';
import { createStaff, staffBranches } from './staff-fixture.mjs';
import { frontendServer } from './server.mjs';

const branches = staffBranches.map((branch) => ({ ...branch }));
const staff = createStaff();
const catalog = createCatalog();
const inventory = createInventory(catalog.lists.productos);
const commerce = createCommerce(catalog.lists.productos);
const pos = createPos(catalog.lists.productos);
let recent = false;
// Tiempo de respuesta simulado, para poder ver las cargas.
const delay = Number(process.env.DELAY ?? 700);
const blank = { codigo_postal: null, telefono: null, latitud: null, longitud: null };
const api = createServer(async (request, response) => {
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { pathname: path, searchParams } = new URL(request.url, 'http://localhost');
  const raw = Buffer.concat(chunks);
  const json = request.headers['content-type']?.includes('json');
  const text = json ? raw.toString() : '';
  const body = text ? JSON.parse(text) : {};
  await new Promise((ready) => setTimeout(ready, delay));
  const send = (status, value) =>
    response.writeHead(status, { 'content-type': 'application/json' }).end(JSON.stringify(value));
  const token = request.headers.authorization?.split('.')[1];
  const role = token ? JSON.parse(Buffer.from(token, 'base64url')).sub : 1;
  if (path === '/auth/login') {
    recent = role === 1 && !!token;
    return send(200, session(token ? role : /caja/i.test(body.identifier) ? 2 : 1));
  }
  if (path === '/auth/me')
    return send(200, {
      ...profile(role),
      ...(role === 2 && { permisos: ['vender', 'operar_caja', 'gestionar_pedidos', 'repartir'] }),
    });
  // Permite revisar «Confirma tu identidad» al registrar un administrador.
  if (path === '/administradores' && request.method === 'POST' && !recent)
    return send(403, { detail: 'Vuelve a iniciar sesión para confirmar la operación' });
  const reply =
    pos.handle(path, request.method, searchParams, body, role, request.headers['idempotency-key']) ??
    staff.handle(path, request.method, searchParams, body) ??
    inventory.handle(path, request.method, searchParams, body) ??
    commerce.handle(path, request.method, searchParams, body) ??
    catalog.handle(path, request.method, searchParams, json ? body : raw);
  if (reply?.status === 204) return response.writeHead(204).end();
  if (reply?.body)
    return response.writeHead(reply.status, { 'content-type': reply.contentType }).end(reply.body);
  if (reply) return send(reply.status, reply.json);
  const [, id, action] = path.match(/^\/sucursales(?:\/(\d+))?(?:\/(\w+))?$/) ?? [];
  const branch = branches.find((item) => item.id === Number(id));
  const write = ['POST', 'PATCH', 'DELETE'].includes(request.method);
  if (!path.startsWith('/sucursales') || (!id && !write))
    return send(200, apiAnswer(path, request.method, branches));
  if (id && !branch) return send(404, { detail: 'Sucursal no encontrada' });
  if (!write) return send(200, branch);
  if (request.method === 'DELETE' || action) {
    branch.activo = !!action;
    return action ? send(200, branch) : response.writeHead(204).end();
  }
  const data = body;
  if (data.codigo) data.codigo = data.codigo.toUpperCase();
  if (data.codigo && branches.some((item) => item !== branch && item.codigo === data.codigo))
    return send(409, { detail: 'Ya existe una sucursal con este código' });
  const now = new Date().toISOString();
  if (branch) return send(200, Object.assign(branch, data, { updated_at: now }));
  const created = {
    ...blank,
    ...data,
    id: branches.length + 1,
    activo: true,
    created_at: now,
    updated_at: now,
  };
  branches.push(created);
  send(201, created);
});
await new Promise((ready) => api.listen(0, '127.0.0.1', ready));
process.env.DG_TEST_API = 'http://127.0.0.1:' + api.address().port;
const { url } = await frontendServer({
  port: Number(process.env.PORT ?? 4220),
  config: { geocoding: { provider: 'photon', url: 'https://photon.komoot.io/' } },
});
console.log('Revisión: ' + url.replace('127.0.0.1', 'localhost') + '/login');
