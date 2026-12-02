// Pantallas sin sesión. Solo se abren y se miden: no se envía ningún formulario.
import { test } from '@playwright/test';
import { checkScreen, type Screen } from './screens';

const SCREENS: Screen[] = [
  { name: 'bienvenida', path: '/welcome' },
  { name: 'login', path: '/login' },
  { name: 'registro', path: '/register' },
  { name: 'recuperar-contrasena', path: '/forgot-password' },
];

for (const screen of SCREENS) {
  test(`público · ${screen.name}`, async ({ page }, testInfo) => {
    await checkScreen(page, testInfo, 'publico', screen);
  });
}
