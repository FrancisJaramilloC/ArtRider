/// <reference types="node" />
// Rutas de sesiones y capturas ancladas a artrider-mobile/tests (no a la carpeta desde la que se lance
// el comando), para que siempre caigan en carpetas ignoradas por git.
import path from 'node:path';

const TESTS_DIR = path.resolve(__dirname, '..');

export const AUTH_DIR = path.join(TESTS_DIR, '.auth');
export const SCREENSHOTS_DIR = path.join(TESTS_DIR, 'screenshots');

export const RIDER_STATE = path.join(AUTH_DIR, 'rider.json');
export const PARTNER_STATE = path.join(AUTH_DIR, 'partner.json');
