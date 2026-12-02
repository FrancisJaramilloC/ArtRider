// Recorrido del Partner con su propia sesión (tests/.auth/partner.json). Solo lectura.
import { test } from '@playwright/test';
import { checkScreen, type Screen } from './screens';

const SCREENS: Screen[] = [
  { name: 'hoy', path: '/today' },
  { name: 'anuncios', path: '/listings' },
  { name: 'calendario', path: '/calendar' },
  { name: 'mensajes', path: '/today', tab: 'Mensajes' },
  { name: 'menu', path: '/menu' },
  { name: 'ganancias', path: '/provider/earnings' },
  { name: 'reservas', path: '/provider/bookings' },
  { name: 'resenas', path: '/provider/reviews' },
  { name: 'ajustes', path: '/provider/settings' },
];

for (const screen of SCREENS) {
  test(`partner · ${screen.name}`, async ({ page }, testInfo) => {
    await checkScreen(page, testInfo, 'partner', screen);
  });
}
