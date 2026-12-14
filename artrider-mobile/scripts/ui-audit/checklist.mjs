// Con la vista web de Expo en ejecución, desde artrider-mobile:
// node scripts/ui-audit/checklist.mjs
// AUDIT_BASE permite indicar otro puerto local. Las peticiones externas se interceptan.
import assert from 'node:assert/strict';
import { after, test } from 'node:test';
import { setTimeout as wait } from 'node:timers/promises';
import { chromium } from 'playwright-core';

const base = new URL(process.env.AUDIT_BASE ?? 'http://localhost:8082');
assert(['localhost', '127.0.0.1', '[::1]'].includes(base.hostname), 'Usa una vista de Expo local.');

const devices = [
  { name: 'iPhone 14', viewport: { width: 390, height: 844 } },
  { name: 'Pixel 7', viewport: { width: 412, height: 915 } },
  { name: 'iPhone SE', viewport: { width: 375, height: 667 }, apiDelay: 5000 },
];

const browser = await chromium.launch({
  channel: 'chrome',
  args: ['--disable-crash-reporter', '--disable-crashpad-for-testing'],
});
after(() => browser.close());

async function openPage(viewport, check, apiDelay = 0) {
  const context = await browser.newContext({ viewport, isMobile: true, hasTouch: true, serviceWorkers: 'block' });
  try {
    const externalWrites = [];
    let pricingResponse;
    await context.route(/^https?:/, async (route) => {
      const request = route.request();
      const url = new URL(request.url());
      const method = request.method();
      if (url.origin === base.origin && (method === 'GET' || method === 'HEAD')) return route.continue();
      if (url.pathname.startsWith('/rest/v1/') && method === 'GET') {
        const response = { json: [], headers: { 'access-control-allow-origin': '*' } };
        if (apiDelay && url.pathname === '/rest/v1/pricing_settings') {
          pricingResponse = wait(apiDelay).then(() => route.fulfill(response));
          return pricingResponse;
        }
        return route.fulfill(response);
      }
      if (method === 'OPTIONS') {
        return route.fulfill({ status: 204, headers: { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': 'GET, OPTIONS' } });
      }
      if (method !== 'GET' && method !== 'HEAD') externalWrites.push(`${method} ${url.pathname}`);
      return route.abort('blockedbyclient');
    });
    const page = await context.newPage();
    page.setDefaultNavigationTimeout(150_000);
    page.setDefaultTimeout(30_000);
    const errors = [];
    page.on('pageerror', (error) => errors.push(error.message));
    try {
      await check(page);
    } catch (error) {
      if (errors.length) throw new AggregateError([error, ...errors.map((message) => new Error(message))], 'La página lanzó errores de JavaScript.');
      throw error;
    } finally {
      await pricingResponse;
    }
    if (apiDelay) assert(pricingResponse, 'La prueba debe interceptar una consulta de tarifas.');
    assert.deepEqual(errors, [], 'La página lanzó errores de JavaScript.');
    assert.deepEqual(externalWrites, [], 'La prueba intentó escribir datos.');
  } finally {
    await context.close();
  }
}

test('Galería: miniatura, texto alternativo del visor y cierre', async () => {
  await openPage(devices[0].viewport, async (page) => {
    await page.goto(new URL('/dev-gallery?s=photos', base).href);
    const gallery = page.getByTestId('photos-3');
    await gallery.getByRole('button', { name: 'Ver Galería de ejemplo, foto 1 de 3' }).waitFor();
    await gallery.getByLabel('Galería de ejemplo, foto 1 de 3. Toca para ver a pantalla completa', { exact: true }).click();
    await page.getByAltText('Galería de ejemplo, foto 1 de 3', { exact: true }).waitFor();
    const close = page.getByRole('button', { name: 'Cerrar visor' });
    await close.click();
    await close.waitFor({ state: 'hidden' });
  });
});

for (const { name, viewport, apiDelay } of devices) {
  const networkLabel = apiDelay ? ` con una respuesta de tarifas demorada ${apiDelay / 1000} s` : '';
  test(`${name}: restablecimiento sin código${networkLabel}`, async () => {
    await openPage(viewport, async (page) => {
      await page.goto(new URL('/reset-password', base).href, { waitUntil: 'domcontentloaded' });
      await page.getByText('Este enlace no es válido o ya expiró. Solicita uno nuevo.', { exact: true }).waitFor();
      assert.equal(new URL(page.url()).pathname, '/reset-password');
      const login = page.getByRole('link', { name: 'Volver a iniciar sesión' });
      await login.waitFor();
      const target = await login.boundingBox();
      assert(target && target.height >= 44 && target.width >= 44, 'El enlace debe medir al menos 44 × 44 px.');
      assert(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), 'La pantalla desborda horizontalmente.');
    }, apiDelay);
  });
}
