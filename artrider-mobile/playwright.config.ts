/// <reference types="node" />
// Pruebas visuales de la vista web (solo desarrollo). La base de Supabase es PRODUCCIÓN:
// los tests solo navegan y leen; tests/visual/guard.ts aborta cualquier escritura.
import path from 'node:path';
import { defineConfig, type Project } from '@playwright/test';
import { PARTNER_STATE, RIDER_STATE, SCREENSHOTS_DIR } from './tests/visual/paths';

const PORT = 8082;
const BASE_URL = `http://localhost:${PORT}`;
const PNPM = process.platform === 'win32' ? 'pnpm.cmd' : 'pnpm';

export const VIEWPORTS = [
  { name: 'iphone-14', width: 390, height: 844 },
  { name: 'iphone-se', width: 375, height: 667 },
  { name: 'pixel-7', width: 412, height: 915 },
] as const;

const hasRider = Boolean(process.env.PW_RIDER_EMAIL && process.env.PW_RIDER_PASSWORD);
const hasPartner = Boolean(process.env.PW_PARTNER_EMAIL && process.env.PW_PARTNER_PASSWORD);

function deviceUse(vp: (typeof VIEWPORTS)[number]) {
  return {
    viewport: { width: vp.width, height: vp.height },
    deviceScaleFactor: 2,
    isMobile: true,
    hasTouch: true,
  };
}

const projects: Project[] = VIEWPORTS.map((vp) => ({
  name: `publico-${vp.name}`,
  testMatch: /publico\.spec\.ts/,
  use: deviceUse(vp),
}));

if (hasRider) {
  projects.push({ name: 'setup-rider', testMatch: /rider\.setup\.ts/ });
  for (const vp of VIEWPORTS) {
    projects.push({
      name: `rider-${vp.name}`,
      testMatch: /rider\.spec\.ts/,
      dependencies: ['setup-rider'],
      use: { ...deviceUse(vp), storageState: RIDER_STATE },
    });
  }
}

if (hasPartner) {
  projects.push({ name: 'setup-partner', testMatch: /partner\.setup\.ts/ });
  for (const vp of VIEWPORTS) {
    projects.push({
      name: `partner-${vp.name}`,
      testMatch: /partner\.spec\.ts/,
      dependencies: ['setup-partner'],
      use: { ...deviceUse(vp), storageState: PARTNER_STATE },
    });
  }
}

export default defineConfig({
  testDir: path.join(__dirname, 'tests', 'visual'),
  outputDir: path.join(__dirname, 'tests', 'test-results'),
  fullyParallel: false,
  workers: 1,
  retries: 0,
  timeout: 120_000,
  reporter: [
    ['list'],
    ['json', { outputFile: path.join(SCREENSHOTS_DIR, 'resultados.json') }],
    ['html', { open: 'never', outputFolder: path.join(__dirname, 'tests', 'playwright-report') }],
  ],
  use: {
    baseURL: BASE_URL,
    channel: 'msedge',
    headless: true,
    locale: 'es-EC',
    trace: 'off',
  },
  projects,
  webServer: {
    command: `${PNPM} exec expo start --web --port ${PORT}`,
    url: BASE_URL,
    env: { CI: '1', BROWSER: 'none' },
    reuseExistingServer: true,
    timeout: 240_000,
    stdout: 'ignore',
    stderr: 'pipe',
  },
});
