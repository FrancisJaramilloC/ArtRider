// Recorrido del Rider con su propia sesión (tests/.auth/rider.json). Solo lectura.
import { test } from '@playwright/test';
import { checkScreen, type Screen } from './screens';

const SCREENS: Screen[] = [
  { name: 'home', path: '/' },
  { name: 'reservas', path: '/reservations' },
  { name: 'mensajes', path: '/messages' },
  { name: 'perfil', path: '/profile' },
  { name: 'favoritos', path: '/favorites' },
  { name: 'carrito', path: '/cart' },
  { name: 'editar-perfil', path: '/profile/edit' },
];

// No cargan en web (librerías nativas sustituidas por stubs): se marcan, no se prueban.
const NATIVE_ONLY = ['mapa (/map, react-native-maps)', 'checkout y pago (/checkout/*, WebView de Kushki)'];

for (const screen of SCREENS) {
  test(`rider · ${screen.name}`, async ({ page }, testInfo) => {
    await checkScreen(page, testInfo, 'rider', screen);
  });
}

for (const name of NATIVE_ONLY) {
  test(`rider · ${name}`, async () => {
    test.skip(true, 'Solo nativo: no carga en web; confirmar en emulador o iPhone.');
  });
}
