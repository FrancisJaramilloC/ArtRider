/// <reference types="node" />
// Recorrido común: abrir una pantalla (solo lectura), capturarla y revisar el layout.
import path from 'node:path';
import { expect, type Page, type TestInfo } from '@playwright/test';
import { installReadOnlyGuard } from './guard';
import { measureLayout } from './measure';
import { SCREENSHOTS_DIR } from './paths';

export type Role = 'publico' | 'rider' | 'partner';

export interface Screen {
  name: string;
  path: string;
  /** Pestaña a pulsar después de abrir `path` (navegación local, no escribe datos). */
  tab?: string;
}

const TOLERANCE = 1.5;
const SETTLE_MS = 2500;

export function screenshotPath(role: Role, testInfo: TestInfo, name: string): string {
  const device = testInfo.project.name.replace(`${role}-`, '');
  return path.join(SCREENSHOTS_DIR, role, device, `${name}.png`);
}

async function settle(page: Page): Promise<void> {
  await page.waitForLoadState('networkidle', { timeout: 15_000 }).catch(() => undefined);
  await page.waitForTimeout(SETTLE_MS);
}

export async function checkScreen(page: Page, testInfo: TestInfo, role: Role, screen: Screen): Promise<void> {
  const blocked = await installReadOnlyGuard(page);
  const pageErrors: string[] = [];
  page.on('pageerror', (error) => pageErrors.push(error.message.slice(0, 120)));

  await page.goto(screen.path, { waitUntil: 'domcontentloaded' });
  await settle(page);
  if (screen.tab) {
    await page.getByRole('tab', { name: screen.tab }).or(page.getByText(screen.tab, { exact: true })).first().click();
    await settle(page);
  }

  await page.screenshot({ path: screenshotPath(role, testInfo, screen.name), fullPage: true });

  const pathname = new URL(page.url()).pathname;
  if (role !== 'publico') {
    expect(pathname.startsWith('/login') || pathname.startsWith('/welcome'), `${screen.name}: la sesión no se mantuvo (redirigió a ${pathname})`).toBe(false);
  }
  const bodyText = (await page.locator('body').innerText()).trim();
  expect(bodyText.length, `${screen.name}: la pantalla quedó en blanco`).toBeGreaterThan(0);
  expect.soft(pageErrors, `${screen.name}: errores de JavaScript en la página`).toEqual([]);

  const m = await measureLayout(page);
  testInfo.annotations.push({ type: 'medicion', description: `${screen.name}: ${JSON.stringify(m)}` });

  expect.soft(m.scrollWidth, `${screen.name}: desborde horizontal (${m.overflowing.join(', ')})`).toBeLessThanOrEqual(m.viewportWidth + 1);
  expect.soft(m.overflowing, `${screen.name}: elementos más anchos que la pantalla`).toEqual([]);
  expect.soft(m.offscreen, `${screen.name}: elementos táctiles fuera de pantalla`).toEqual([]);
  expect.soft(m.smallTargets, `${screen.name}: objetivos táctiles menores a 44 px`).toEqual([]);
  expect.soft(m.clippedText, `${screen.name}: texto cortado`).toEqual([]);
  if (m.marginLeft !== null && m.marginRight !== null) {
    const diff = Math.abs(m.marginLeft - m.marginRight);
    expect.soft(diff, `${screen.name}: desalineación, margen izq ${m.marginLeft.toFixed(1)} vs der ${m.marginRight.toFixed(1)}`).toBeLessThanOrEqual(TOLERANCE);
  }
  // Si la app intentó escribir algo, el candado lo bloqueó: se reporta como fallo.
  expect(blocked, `${screen.name}: la pantalla intentó escribir en Supabase (bloqueado)`).toEqual([]);
}
