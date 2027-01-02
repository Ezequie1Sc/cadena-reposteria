// Revisión visual con una API en memoria. No se conecta al backend ni guarda datos.
// Uso: npm run build && npm run preview. Cualquier correo y contraseña inician sesión.
import { createServer } from 'node:http';
import { apiAnswer } from './branch-fixture.mjs';
import { createStaff, staffBranches } from './staff-fixture.mjs';
import { frontendServer } from './server.mjs';

const branches = staffBranches.map((branch) => ({ ...branch }));
const staff = createStaff();
// Tiempo de respuesta simulado, para poder ver las cargas.
const delay = Number(process.env.DELAY ?? 700);
const blank = { codigo_postal: null, telefono: null, latitud: null, longitud: null };
const api = createServer(async (request, response) => {
  const chunks = [];
  for await (const chunk of request) chunks.push(chunk);
  const { pathname: path, searchParams } = new URL(request.url, 'http://localhost');
  const text = Buffer.concat(chunks).toString();
  await new Promise((ready) => setTimeout(ready, delay));
  const send = (status, value) =>
    response.writeHead(status, { 'content-type': 'application/json' }).end(JSON.stringify(value));
  const account = staff.handle(path, request.method, searchParams, text ? JSON.parse(text) : {});
  if (account) return send(account.status, account.json);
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
  const data = JSON.parse(text);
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
