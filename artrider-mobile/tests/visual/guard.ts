// Candado de solo lectura: Supabase es PRODUCCIÓN. Aborta toda petición que pueda escribir datos.
// Permitido: GET/HEAD, el login (POST /auth/v1/token) y RPC de lectura (POST /rest/v1/rpc/get_*).
import type { Page, Request } from '@playwright/test';

const READ_METHODS = new Set(['GET', 'HEAD', 'OPTIONS']);
const READ_RPC = /\/rest\/v1\/rpc\/get_[a-z0-9_]+$/;
const AUTH_TOKEN = /\/auth\/v1\/token$/;

export interface BlockedRequest {
  method: string;
  path: string;
}

function isAllowed(request: Request): boolean {
  if (READ_METHODS.has(request.method())) return true;
  const path = new URL(request.url()).pathname;
  return AUTH_TOKEN.test(path) || READ_RPC.test(path);
}

/** Instala el candado en la página y devuelve la lista (viva) de peticiones bloqueadas. */
export async function installReadOnlyGuard(page: Page): Promise<BlockedRequest[]> {
  const blocked: BlockedRequest[] = [];
  const patterns = ['**/rest/v1/**', '**/auth/v1/**', '**/functions/v1/**', '**/storage/v1/**'];
  for (const pattern of patterns) {
    await page.route(pattern, async (route) => {
      const request = route.request();
      if (isAllowed(request)) {
        await route.continue();
        return;
      }
      // Solo método y ruta: nunca cuerpos ni cabeceras (pueden llevar tokens).
      blocked.push({ method: request.method(), path: new URL(request.url()).pathname });
      await route.abort('blockedbyclient');
    });
  }
  return blocked;
}
