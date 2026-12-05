# Pruebas locales

## Verificación general

- Desde la raíz, en PowerShell, ejecutar `.\scripts\verificar.ps1`. Para otro checkout, pasar `-Raiz <ruta>`. Requiere las dependencias locales del móvil. Ejecuta tipos, lint y los archivos `artrider-mobile/scripts/test-*.ts`. Imprime `OK` o `FALLO` con hasta 40 líneas de salida y devuelve 0 o 1. Fuente: `scripts/verificar.ps1` → parámetro `Raiz`, `Invoke-Paso`, `Stop-ConFallo`, bloque principal.
- Playwright se ejecuta por separado. Fuente: `scripts/verificar.ps1` → bloque principal; `artrider-mobile/playwright.config.ts` → `defineConfig`.

## Pruebas de Node

- Desde `artrider-mobile/` ejecutar `pnpm.cmd test:listing`, `pnpm.cmd test:orders`, `pnpm.cmd test:partner`, `pnpm.cmd test:calendar` o `pnpm.cmd test:pricing`. Los scripts móviles usan aserciones de Node y se ejecutan directamente con borrado de tipos. Fuentes: `artrider-mobile/package.json` → sección `scripts`; `artrider-mobile/scripts/test-listing.ts`, `artrider-mobile/scripts/test-orders.ts`, `artrider-mobile/scripts/test-partner.ts`, `artrider-mobile/scripts/test-calendar.ts`, `artrider-mobile/scripts/test-pricing.ts` → función `eq` en cada archivo.
- La suite de ganchos versionada sí usa `node:test`. Para ejecutarla desde la raíz, usar `node --test docs/flujo-automatico/claude/hooks/hooks.test.mjs`. El verificador usa `node --test` sobre la copia local en `.claude/hooks/hooks.test.mjs` cuando existe. Fuentes: `docs/flujo-automatico/claude/hooks/hooks.test.mjs` → importación de `test`; `scripts/verificar.ps1` → `Invoke-Paso`, bloque de ganchos.

## Playwright visual

- Desde `artrider-mobile/` ejecutar `pnpm.cmd exec playwright test`. La configuración usa Edge sin ventana y arranca o reutiliza la vista web de Expo en el puerto 8082. Los proyectos usan tamaños de iPhone 14, iPhone SE y Pixel 7. Fuente: `artrider-mobile/playwright.config.ts` → `defineConfig`, `VIEWPORTS`, `deviceUse`.
- Hay proyectos públicos y dos roles con sesión. La configuración registra los proyectos de cada rol solo si su entorno ya suministra las credenciales correspondientes. Los setups guardan estados de sesión separados. Fuentes: `artrider-mobile/playwright.config.ts` → `projects`, `defineConfig`; `artrider-mobile/tests/visual/login.ts` → `readCredentials`, `loginAndSave`; `artrider-mobile/tests/visual/rider.setup.ts` y `partner.setup.ts` → llamadas a `loginAndSave`.
- **Rider.** Por ejemplo, ejecutar `pnpm.cmd exec playwright test --project=rider-iphone-14`. Abre Home, Reservas, Mensajes, Perfil, Favoritos, Carrito y Editar perfil. Fuente: `artrider-mobile/playwright.config.ts` → `projects`; `artrider-mobile/tests/visual/rider.spec.ts` → `SCREENS`, casos `rider · …`.
- **Partner.** Por ejemplo, ejecutar `pnpm.cmd exec playwright test --project=partner-iphone-14`. Abre Hoy, Anuncios, Calendario, Mensajes, Menú, Ganancias, Reservas, Reseñas y Ajustes. Fuente: `artrider-mobile/playwright.config.ts` → `projects`; `artrider-mobile/tests/visual/partner.spec.ts` → `SCREENS`, casos `partner · …`.
- **Público.** Por ejemplo, ejecutar `pnpm.cmd exec playwright test --project=publico-iphone-14`. Abre Bienvenida, Inicio de sesión, Registro y Recuperar contraseña. Fuentes: `artrider-mobile/playwright.config.ts` → `projects`; `artrider-mobile/tests/visual/publico.spec.ts` → `SCREENS`, casos `público · …`.
- Cada caso web que llama a `checkScreen` abre una pantalla, toma una captura y ejecuta verificaciones de presentación. Las capturas se guardan en `artrider-mobile/tests/screenshots/`. Para comprobar la UI nativa se usa iPhone o emulador. Fuentes: `artrider-mobile/tests/visual/screens.ts` → `checkScreen`, `screenshotPath`; `artrider-mobile/tests/visual/paths.ts` → `SCREENSHOTS_DIR`; `artrider-mobile/tests/visual/rider.spec.ts` → `NATIVE_ONLY`.
- **No verificado:** ejecución de Playwright con las sesiones de ambos roles y recorridos nativos en iPhone o emulador.
