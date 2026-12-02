// Login de solo lectura para los setups de Playwright. Nunca imprime ni captura credenciales.
import { expect, type Page } from '@playwright/test';
import { installReadOnlyGuard } from './guard';

export interface Credentials {
  email: string;
  password: string;
}

// Lectura estática de cada variable (expo/no-dynamic-env-var). Solo se nombran, nunca se imprimen.
const ROLE_ENV = {
  rider: { email: process.env.PW_RIDER_EMAIL, password: process.env.PW_RIDER_PASSWORD, names: 'PW_RIDER_EMAIL, PW_RIDER_PASSWORD' },
  partner: { email: process.env.PW_PARTNER_EMAIL, password: process.env.PW_PARTNER_PASSWORD, names: 'PW_PARTNER_EMAIL, PW_PARTNER_PASSWORD' },
} as const;

export function readCredentials(role: keyof typeof ROLE_ENV): Credentials {
  const { email, password, names } = ROLE_ENV[role];
  if (!email || !password) throw new Error(`Faltan variables de entorno: ${names}`);
  return { email, password };
}

export async function loginAndSave(page: Page, creds: Credentials, statePath: string): Promise<void> {
  await installReadOnlyGuard(page);
  await page.goto('/login', { waitUntil: 'domcontentloaded' });
  await page.getByPlaceholder('tu@email.com').fill(creds.email);
  await page.getByPlaceholder('Tu contraseña').fill(creds.password);
  await page.getByText('Iniciar sesión', { exact: true }).last().click();
  await page.waitForURL((url) => !url.pathname.startsWith('/login'), { timeout: 45_000 });
  await expect(page).not.toHaveURL(/\/(login|welcome)/);
  await page.waitForTimeout(2_000);
  await page.context().storageState({ path: statePath });
}
