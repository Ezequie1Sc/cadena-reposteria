import { describe, test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { chromium } from 'playwright-core';
import { frontendServer } from './server.mjs';
import { createStaff, openStaff } from './staff-fixture.mjs';

let browser, server;
before(async () => {
  server = await frontendServer();
  browser = await chromium.launch(
    process.env.CHROME_PATH ? { executablePath: process.env.CHROME_PATH } : { channel: 'chrome' },
  );
});
after(async () => {
  await browser?.close();
  await server?.close();
});

async function start(t, { context, ...options } = {}) {
  const session = await browser.newContext({
    viewport: { width: 1280, height: 900 },
    reducedMotion: 'reduce',
    ...context,
  });
  const page = await session.newPage();
  page.setDefaultTimeout(8000);
  const errors = [];
  page.on('pageerror', (error) => errors.push(error.message));
  t.after(async () => {
    await session.close();
    assert.deepEqual(errors, []);
  });
  return { page, dialog: page.locator('dialog.dg-modal'), ...(await openStaff(page, server.url, options)) };
}
const field = (page, name) => page.locator('#account-' + name);
const state = (page, name, value) =>
  page.locator(`dg-field[data-state=${value}] #account-${name}`).waitFor();
const text = (scope, value) => scope.getByText(value).first().waitFor();
const see = (page, name) => page.getByRole('button', { name: 'Ver cuenta de ' + name }).click();
const press = (page, name) => page.getByRole('button', { name, exact: true }).click();
const writes = (calls) => calls.filter((c) => c.method !== 'GET' && c.path !== '/auth/login');
async function axe(page) {
  await page.addScriptTag({ path: 'node_modules/axe-core/axe.min.js' });
  return page.evaluate(async () =>
    (
      await window.axe.run(document, { runOnly: ['wcag2a', 'wcag2aa', 'wcag21aa'] })
    ).violations.flatMap((v) => v.nodes.map((n) => [v.id, n.target, n.failureSummary])),
  );
}

describe('Empleados y administradores', { concurrency: 4 }, () => {
  test('Editar empleado muestra sus datos, bloquea el usuario y envía el mismo contrato', async (t) => {
    const { page, dialog, calls } = await start(t);
    await see(page, 'María José Gómez');
    await text(dialog, 'Sucursal Centro');
    await press(page, 'Editar');
    await dialog.getByRole('heading', { level: 2, name: 'Editar empleado' }).waitFor();
    assert.equal(await field(page, 'nombre').inputValue(), 'María José');
    assert.equal(await field(page, 'username').getAttribute('readonly'), '');
    await text(dialog, 'El nombre de usuario no se puede cambiar.');
    assert.equal(await dialog.locator('[aria-invalid=true]').count(), 0);
    await text(dialog, '2 de 4');
    await field(page, 'nombre').fill('   ');
    await text(dialog, 'Ingresa el nombre. No uses solo espacios.');
    await field(page, 'nombre').fill(' Josefa ');
    await state(page, 'nombre', 'valid');
    await dialog.getByRole('checkbox', { name: 'Repartir' }).check();
    await press(page, 'Guardar cambios');
    await text(dialog, 'Cambios guardados');
    assert.deepEqual(writes(calls), [
      {
        path: '/empleados/13',
        method: 'PATCH',
        query: {},
        body: {
          nombre: 'Josefa',
          apellido: 'Gómez',
          email: null,
          telefono: '999 123 4502',
          permisos: ['vender', 'gestionar_pedidos', 'repartir'],
          puesto: 'Encargada de turno',
          sucursal_id: 1,
        },
      },
    ]);
    await text(page.locator('tbody'), 'Josefa Gómez');
  });

  test('Los mensajes explican el dato incorrecto y cómo corregirlo', async (t) => {
    const { page, dialog, calls } = await start(t);
    await press(page, 'Registrar empleado');
    for (const [name, value, message] of [
      ['email', 'ana', 'Falta la arroba. Escríbelo como nombre@correo.com.'],
      ['email', '@correo.com', 'Falta el nombre antes de la arroba'],
      ['email', 'ana@', 'Falta el dominio después de la arroba'],
      ['telefono', '999123456', 'necesita al menos 10 caracteres. Falta 1.'],
      ['username', 'añb#', 'Quita «ñ #»'],
      ['username', 'ana lopez', 'El nombre de usuario no puede llevar espacios.'],
      ['username', 'ab', 'Usa al menos 3 caracteres. Ahora tiene 2.'],
      ['username', 'a'.repeat(51), 'Usa como máximo 50 caracteres. Ahora tiene 51.'],
    ]) {
      await field(page, name).fill(value);
      await text(dialog, message);
      await state(page, name, 'invalid');
    }
    await field(page, 'email').fill('');
    await state(page, 'email', 'neutral');
    await field(page, 'puesto').focus();
    await field(page, 'nombre').focus();
    await text(dialog, 'Ingresa el puesto.');
    await field(page, 'sucursal_id').focus();
    await field(page, 'nombre').focus();
    await text(dialog, 'Selecciona una sucursal.');
    await dialog.locator('[type=submit]').click();
    assert.deepEqual(writes(calls), []);
  });

  test('Los rechazos conocidos se explican, conservan los datos y permiten reintentar', async (t) => {
    const { page, dialog, calls } = await start(t);
    await see(page, 'Ana López');
    await press(page, 'Editar');
    await dialog.getByRole('checkbox', { name: 'Vender' }).uncheck();
    await press(page, 'Guardar cambios');
    await text(dialog, 'El empleado tiene un turno de caja abierto.');
    assert.equal(await page.locator('.account-notice:focus').count(), 1);
    assert.equal(await dialog.getByRole('checkbox', { name: 'Vender' }).isChecked(), false);
    assert.equal(await field(page, 'nombre').isEnabled(), true);
    await dialog.getByRole('checkbox', { name: 'Vender' }).check();
    await press(page, 'Guardar cambios');
    await text(dialog, 'Cambios guardados');
    assert.equal(writes(calls).length, 2);
  });

  test('Sucursal no habilitada: sigue visible y el rechazo se asocia a su campo', async (t) => {
    const { page, dialog, calls } = await start(t);
    await see(page, 'Sofía Canul');
    await press(page, 'Editar');
    const branch = field(page, 'sucursal_id');
    assert.equal(
      await branch.evaluate((e) => e.selectedOptions[0].text),
      'Sucursal #9 (no habilitada)',
    );
    await press(page, 'Guardar cambios');
    await text(dialog, 'Esta sucursal no está habilitada. Selecciona otra.');
    await page.locator('#account-sucursal_id:focus[aria-invalid=true]').waitFor();
    // Reintentar sin cambios vuelve a consultar al servidor.
    await press(page, 'Guardar cambios');
    await page.waitForFunction(() => !document.querySelector('#account-form[aria-busy=true]'));
    assert.equal(writes(calls).length, 2);
    await branch.selectOption({ label: 'Sucursal Norte' });
    await press(page, 'Guardar cambios');
    await text(dialog, 'Cambios guardados');
  });

  test('Errores de validación del servidor llegan a cada campo, incluidos los permisos', async (t) => {
    const detail = [
      { loc: ['body', 'email'], type: 'value_error', msg: 'value is not a valid email address' },
      { loc: ['body', 'nombre'], type: 'string_too_long', msg: 'x', ctx: { max_length: 100 } },
      { loc: ['body', 'permisos', 0], type: 'literal_error', msg: 'Input should be…' },
    ];
    const { page, dialog } = await start(t, {
      api: ({ method }) => (method === 'PATCH' ? { status: 422, json: { detail } } : undefined),
    });
    await see(page, 'Ana López');
    await press(page, 'Editar');
    await press(page, 'Guardar cambios');
    await text(dialog, 'Usa como máximo 100 caracteres.');
    await text(dialog, 'Ingresa un correo electrónico válido');
    await text(dialog, 'Revisa los permisos seleccionados.');
    await page.locator('#account-nombre:focus').waitFor();
    assert.doesNotMatch(await dialog.innerText(), /value is not|Input should/);
    await dialog.getByRole('checkbox', { name: 'Repartir' }).check();
    await dialog.getByText('Revisa los permisos seleccionados.').waitFor({ state: 'detached' });
  });

  test('Mientras guarda: campos deshabilitados, botón ocupado y diálogo protegido', async (t) => {
    const gate = Promise.withResolvers();
    const { page, dialog, calls } = await start(t, {
      api: async ({ method }) => void (method === 'PATCH' && (await gate.promise)),
    });
    await see(page, 'Ana López');
    await press(page, 'Editar');
    await dialog.locator('[type=submit]').click();
    await text(dialog, 'Guardando…');
    await state(page, 'nombre', 'disabled');
    assert.equal(await dialog.locator('[type=submit]').isDisabled(), true);
    assert.equal(await dialog.getByRole('button', { name: 'Cerrar' }).isDisabled(), true);
    await page.keyboard.press('Escape');
    assert.equal(await dialog.isVisible(), true);
    gate.resolve();
    await text(dialog, 'Cambios guardados');
    assert.equal(writes(calls).length, 1);
  });

  test('Registrar administrador: sin campos laborales, conflicto y entrega del código', async (t) => {
    const { page, dialog, calls } = await start(t, { module: 'administrators' });
    await press(page, 'Registrar administrador');
    await field(page, 'nombre').waitFor();
    assert.equal(await dialog.locator('dg-field').count(), 5);
    await field(page, 'nombre').fill('Irene');
    await field(page, 'apellido').fill('Cob');
    await field(page, 'username').fill('daniela.ruiz');
    await text(dialog, 'Formato correcto');
    await dialog.locator('[type=submit]').click();
    await text(dialog, 'El nombre de usuario o el correo ya pertenecen a otra cuenta.');
    assert.equal(await field(page, 'nombre').inputValue(), 'Irene');
    // El aviso del diálogo sustituye a la notificación duplicada.
    await page.locator('.toast').waitFor({ state: 'detached' });
    await field(page, 'username').fill('irene.cob');
    await dialog.locator('[type=submit]').click();
    await text(dialog, 'Administrador registrado correctamente.');
    assert.match(await dialog.locator('code').innerText(), /^(?:[A-F0-9]{4}-){7}[A-F0-9]{4}$/);
    assert.deepEqual(writes(calls)[1].body, {
      nombre: 'Irene',
      apellido: 'Cob',
      email: null,
      telefono: null,
      username: 'irene.cob',
    });
    await press(page, 'Listo');
    await dialog.waitFor({ state: 'hidden' });
    await text(page.locator('tbody'), 'Irene Cob');
    assert.equal(await page.locator('code').count(), 0);
  });

  test('Copiar código: confirmación y alternativa manual con el código seleccionado', async (t) => {
    const { page, dialog, calls } = await start(t);
    await see(page, 'Luis Hernández');
    await press(page, 'Generar código de activación');
    await text(dialog, 'los códigos anteriores dejarán de funcionar');
    await press(page, 'Confirmar operación');
    await text(dialog, 'Código de activación generado');
    assert.deepEqual(writes(calls), [
      { path: '/empleados/12/codigo-activacion', method: 'POST', query: {}, body: {} },
    ]);
    const clipboard = (works) =>
      page.evaluate((ok) => {
        const writeText = async (value) => {
          if (!ok) throw Error('bloqueado');
          window.copied = value;
        };
        Object.defineProperty(navigator, 'clipboard', { value: { writeText }, configurable: true });
      }, works);
    const code = await dialog.locator('code').innerText();
    await clipboard(false);
    await press(page, 'Copiar código');
    await text(dialog, 'Selecciona el código y cópialo manualmente.');
    assert.equal(await page.evaluate(() => getSelection().toString()), code);
    await clipboard(true);
    await press(page, 'Copiar código');
    await text(dialog, 'Código copiado.');
    assert.equal(await page.evaluate(() => window.copied), code);
    assert.equal(await dialog.getByText('cópialo manualmente').count(), 0);
  });

  test('Confirmaciones: volver no opera, el conflicto se explica y el resultado se actualiza', async (t) => {
    const { page, dialog, calls } = await start(t);
    await see(page, 'Ana López');
    await press(page, 'Suspender cuenta');
    assert.equal(await dialog.locator('h2:focus').innerText(), 'Suspender cuenta');
    await press(page, 'Volver');
    assert.deepEqual(writes(calls), []);
    await press(page, 'Suspender cuenta');
    await press(page, 'Confirmar operación');
    await text(dialog, 'El empleado tiene un turno de caja abierto.');
    await press(page, 'Cerrar');
    await dialog.waitFor({ state: 'hidden' });
    await see(page, 'María José Gómez');
    await press(page, 'Reactivar cuenta');
    await press(page, 'Confirmar operación');
    await text(dialog, 'Cuenta reactivada');
    await dialog.getByText('Activo', { exact: true }).waitFor();
    await press(page, 'Dar de baja definitivamente');
    await text(dialog, 'Esta operación no se puede deshacer.');
    assert.equal(
      await dialog.getByRole('button', { name: 'Confirmar operación' }).getAttribute('data-tone'),
      'danger',
    );
    await press(page, 'Confirmar operación');
    await text(dialog, 'Esta cuenta está dada de baja y ya no admite cambios.');
    assert.equal(await dialog.getByRole('button', { name: 'Editar' }).count(), 0);
  });

  test('Acciones disponibles por estado y módulo', async (t) => {
    const staff = createStaff(0);
    const operations = async (page, name) => {
      await see(page, name);
      await page.locator('.account-person').waitFor();
      const names = await page.locator('.account-operations button').allInnerTexts();
      await press(page, 'Volver al listado');
      await page.locator('dialog.dg-modal').waitFor({ state: 'hidden' });
      return names.join(' | ');
    };
    const { page } = await start(t, { staff });
    assert.equal(
      await operations(page, 'Ana López'),
      'Restablecer acceso | Revocar sesiones | Suspender cuenta | Dar de baja definitivamente',
    );
    assert.equal(
      await operations(page, 'Luis Hernández'),
      'Generar código de activación | Suspender cuenta | Dar de baja definitivamente',
    );
    assert.equal(
      await operations(page, 'María José Gómez'),
      'Reactivar cuenta | Dar de baja definitivamente',
    );
    assert.equal(await operations(page, 'Carlos Pech'), '');
    const admin = (await start(t, { staff, module: 'administrators' })).page;
    assert.equal(await operations(admin, 'Prueba Local'), 'Revocar sesiones');
    assert.equal(
      await operations(admin, 'Daniela Ruiz'),
      'Restablecer acceso | Revocar sesiones | Suspender cuenta',
    );
    assert.equal(await operations(admin, 'Roberto Maldonado'), 'Generar código de activación');
    assert.equal(await operations(admin, 'Teresa Aguilar'), 'Reactivar cuenta');
  });

  test('Revocar las sesiones propias avisa y cierra la sesión', async (t) => {
    const { page, dialog } = await start(t, { module: 'administrators' });
    await see(page, 'Prueba Local');
    await press(page, 'Revocar sesiones');
    await text(dialog, 'También se cerrará la sesión que usas ahora.');
    await press(page, 'Confirmar operación');
    await page.waitForURL('**/login');
  });

  test('Skeleton visible y sincronizado en listado, sucursales y detalle; error con reintento', async (t) => {
    let hold = Promise.withResolvers();
    let fail = false;
    const { page, dialog } = await start(t, {
      context: { reducedMotion: 'no-preference' },
      api: async ({ path, method }) => {
        if (method !== 'GET' || !/^\/(empleados|sucursales)/.test(path)) return;
        await hold.promise;
        if (fail) return { status: 500, json: { detail: 'InternalError' } };
      },
    });
    await page.getByRole('status', { name: 'Consultando cuentas' }).waitFor();
    await page.getByRole('status', { name: 'Cargando sucursales' }).waitFor();
    const phases = await page.evaluate(() =>
      document
        .getAnimations()
        .filter((a) => a.animationName?.endsWith('dg-sweep'))
        .map((a) => {
          const { delay, duration } = a.effect.getComputedTiming();
          return Math.round((Number(a.startTime) + delay) % duration);
        }),
    );
    assert.ok(phases.length >= 7, String(phases.length));
    const spread = phases.map((p) => Math.min(Math.abs(p - phases[0]), 1320 - Math.abs(p - phases[0])));
    assert.ok(Math.max(...spread) <= 20, 'fases: ' + phases);
    hold.resolve();
    await page.locator('tbody tr').first().waitFor();
    assert.equal(await page.locator('main dg-skeleton').count(), 0);
    fail = true;
    await see(page, 'Ana López');
    await text(dialog, 'El servidor no pudo completar la solicitud.');
    fail = false;
    hold = Promise.withResolvers();
    await dialog.getByRole('button', { name: 'Reintentar' }).click();
    await page.getByRole('status', { name: 'Cargando cuenta' }).waitFor();
    hold.resolve();
    await text(dialog, 'ana.lopez');
  });

  test('Cerrar durante la carga descarta la respuesta tardía', async (t) => {
    const hold = Promise.withResolvers();
    const { page, dialog } = await start(t, {
      api: async ({ path }) => void (path === '/empleados/11' && (await hold.promise)),
    });
    await see(page, 'Ana López');
    await page.getByRole('status', { name: 'Cargando cuenta' }).waitFor();
    await page.keyboard.press('Escape');
    await dialog.waitFor({ state: 'hidden' });
    await see(page, 'Luis Hernández');
    await text(dialog, 'luis.hernandez');
    hold.resolve();
    await page.waitForTimeout(150);
    assert.equal(await dialog.getByText('ana.lopez').count(), 0);
  });

  test('Sin sucursales no se puede enviar el formulario, y se pueden volver a cargar', async (t) => {
    let fail = true;
    const { page, dialog } = await start(t, {
      api: ({ path }) =>
        fail && path === '/sucursales' ? { status: 503, json: { detail: 'x' } } : undefined,
    });
    await text(page.locator('tbody'), 'Ana López');
    await press(page, 'Registrar empleado');
    await text(dialog, 'No se pudieron cargar las sucursales.');
    await field(page, 'nombre').fill('Julia');
    assert.equal(await dialog.locator('[type=submit]').isDisabled(), true);
    fail = false;
    await dialog.getByRole('button', { name: 'Reintentar' }).click();
    await field(page, 'sucursal_id').selectOption({ label: 'Sucursal Norte' });
    assert.equal(await field(page, 'nombre').inputValue(), 'Julia');
    assert.equal(await dialog.locator('[type=submit]').isEnabled(), true);
  });

  test('Filtros, limpieza, estado vacío y paginación conservan la consulta', async (t) => {
    const { page, calls } = await start(t);
    const last = () => calls.filter((c) => c.path === '/empleados').at(-1).query;
    await text(page, '1–20 de 29');
    await page.getByRole('button', { name: 'Siguiente' }).click();
    await text(page, '21–29 de 29');
    assert.deepEqual(last(), { limit: '20', offset: '20' });
    assert.equal(await page.getByRole('button', { name: 'Siguiente' }).isDisabled(), true);
    assert.deepEqual(await page.getByLabel('Estado').locator('option').allInnerTexts(), [
      'Todos',
      'Activo',
      'Pendiente de activación',
      'Suspendido',
      'Baja definitiva',
    ]);
    await page.getByLabel('Estado').selectOption('BAJA');
    await text(page.locator('tbody'), 'Carlos Pech');
    await page.getByLabel('Sucursal', { exact: true }).selectOption({ label: 'Sucursal Norte' });
    await text(page, 'Sin cuentas para esta consulta.');
    assert.deepEqual(last(), { limit: '20', offset: '0', estado: 'BAJA', sucursal_id: '2' });
    await press(page, 'Limpiar');
    await text(page, '1–20 de 29');
    assert.deepEqual(last(), { limit: '20', offset: '0' });
    await page.getByPlaceholder('Nombre o usuario').fill('EMP-00012');
    await page.keyboard.press('Enter');
    await text(page, '1–1 de 1');
  });

  test('Animación de entrada y salida, y foco devuelto al botón de origen', async (t) => {
    const { page, dialog } = await start(t, { context: { reducedMotion: 'no-preference' } });
    const open = page.getByRole('button', { name: 'Registrar empleado' });
    // Se registran desde antes de abrir: leerlas después depende de la carga del equipo.
    await page.evaluate(() => {
      window.played = [];
      document.addEventListener(
        'animationstart',
        (e) => e.target.matches('dialog') && window.played.push(e.animationName),
        true,
      );
    });
    const played = (name) => page.waitForFunction((n) => window.played.includes(n), name);
    await open.click();
    await played('dg-open');
    await page.locator('#account-nombre:focus').waitFor();
    await dialog.getByRole('button', { name: 'Cancelar' }).click();
    await played('dg-close');
    await dialog.waitFor({ state: 'hidden' });
    assert.ok(await open.evaluate((e) => e === document.activeElement));
  });

  for (const [theme, widths] of [
    ['light', [1280, 320]],
    ['dark', [1024, 390]],
    ['cocoa', [1440, 360]],
    ['burgundy', [768, 430]],
  ])
    test(`Tema ${theme}: accesibilidad y ancho en todas las vistas`, async (t) => {
      const { page, dialog } = await start(t, { theme });
      await text(page.locator('tbody'), 'Ana López');
      const audit = async (view) => {
        for (const width of widths) {
          await page.setViewportSize({ width, height: 820 });
          const overflow = await page.evaluate(() => [
            document.documentElement.scrollWidth - innerWidth,
            ...[...document.querySelectorAll('.dg-modal[open] .dg-body, .staff-table')].map(
              (e) => e.scrollWidth - e.clientWidth,
            ),
          ]);
          assert.ok(Math.max(...overflow) <= 0, `${view} ${width}: ${overflow}`);
          assert.deepEqual(await axe(page), [], `${view} ${width}`);
        }
      };
      await audit('listado');
      await press(page, 'Registrar empleado');
      await field(page, 'nombre').fill('Julia');
      await field(page, 'email').fill('julia@');
      await dialog.getByRole('checkbox', { name: 'Vender' }).check();
      await dialog.locator('[type=submit]').click();
      await text(dialog, 'Ingresa el apellido.');
      await audit('registrar');
      await press(page, 'Cancelar');
      await dialog.waitFor({ state: 'hidden' });
      await see(page, 'Ana López');
      await page.locator('.account-person').waitFor();
      await audit('detalle');
      await press(page, 'Editar');
      await audit('editar');
      await press(page, 'Cancelar');
      await press(page, 'Suspender cuenta');
      await press(page, 'Confirmar operación');
      await text(dialog, 'turno de caja abierto');
      await audit('confirmar');
      await press(page, 'Volver');
      await press(page, 'Restablecer acceso');
      await press(page, 'Confirmar operación');
      await dialog.locator('code').waitFor();
      await audit('código');
    });
});
