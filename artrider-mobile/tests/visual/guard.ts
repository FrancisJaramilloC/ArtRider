// Candado de solo lectura: Supabase es PRODUCCIÓN. Aborta toda petición que pueda escribir datos.
//  - /rest/v1 y /storage/v1: GET/HEAD/OPTIONS libres; POST solo a las RPC de lectura de la lista.
//  - /auth/v1: GET libres y el login (POST /auth/v1/token).
//  - /functions/v1: se bloquea TODO (una Edge Function puede escribir aunque reciba un GET).
// Cada RPC nueva se revisa antes de añadirla: nunca por prefijo (get_or_create_* escribe).
// Límite: page.route no cubre WebSockets (Realtime); hoy no escriben tablas.
import type { Page, Request } from '@playwright/test';

const READ_METHODS = new Set(['GET', 'HEAD', 'OPTIONS']);
const AUTH_TOKEN = /\/auth\/v1\/token$/;
const RPC_PATH = /\/rest\/v1\/rpc\/([a-z0-9_]+)$/;

const READ_RPCS = new Set([
  'get_available_units_count',
  'get_cart_total',
  'get_client_booking_detail',
  'get_client_bookings',
  'get_client_order_detail',
  'get_listing_ratings',
  'get_listing_reviews',
  'get_listing_total_units',
  'get_my_conversations',
  'get_package_reviews',
  'get_package_unavailable_dates',
  'get_provider_bookings',
  'get_provider_listing_calendar',
  'get_provider_public_profile',
  'get_unavailable_dates',
]);

export interface BlockedRequest {
  method: string;
  path: string;
}

function isAllowed(request: Request): boolean {
  const { pathname } = new URL(request.url());
  if (pathname.startsWith('/functions/v1/')) return false;
  if (AUTH_TOKEN.test(pathname)) return true;
  const rpc = RPC_PATH.exec(pathname);
  if (rpc) return READ_RPCS.has(rpc[1]);
  return READ_METHODS.has(request.method());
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
