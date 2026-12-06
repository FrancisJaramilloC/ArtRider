# Estado

Actualizado: 2026-12-06. Repositorio público: sin secretos ni datos de usuarios.

- **Flujo de agentes:** PR #28 (lanzador de Codex), #30 (`programador` y `revisor-ligero`) y #31 (endurecimiento del lanzador) unidos. Agentes instalados, sin ejecutar todavía (comprobar en `/agents`).
- **Pendientes del flujo:** ~~primer lanzamiento real de Codex~~ (hecho: `tarea-codex.ps1` ya se ejecutó de verdad; `mintouch-collapsible` unida en el PR #35); `unir-pr.ps1` necesita `-Raiz` con `powershell -File` en PowerShell 5.1; comentario antiguo sobre alcances en `scripts/tarea-codex.ps1`; hallazgos menores de la revisión del #28; usar `origin/develop` en los revisores; tildes y formato de «Subagentes» y «Modelo» en `CLAUDE.md`; registrar como decisión el agente `programador` y la elección de modelo.
- **Bug de PowerShell 5.1 (PR #34, corregido):** `Select-Object -First 1` sobre `git rev-parse` dejaba `$LASTEXITCODE` en -1 y el lanzador paraba al leer el HEAD base. Sin prueba automática para `scripts/`.
- **Notion:** sin actualizar para los PR #34 y #35 (el espacio agotó los bloques gratuitos).
- **Primera corrida nocturna real (2026-12-06, 04:00): `LastTaskResult` 0.** Tomó 3 tareas y dejó los PR #54, #55 y #56 con revisión Opus LIMPIO; Emilio autorizó unirlos y quedaron unidos (`verificar.ps1` OK en `develop`). Duró unos 12 minutos (04:00 a 04:11). Tokens: Codex 140 974 en total (48 902, 48 799 y 43 273 por tarea); revisor Opus 15 917 (14 966 de entrada y 951 de salida; 5 050, 4 905 y 5 962 por PR). Detalle por tarea en `docs/informes-locales/tokens.csv`. **Pendiente: probar #54 (barra de categorías del Home) en el iPhone;** si se ve mal, se revierte con un PR. Hallazgo menor: el título del PR #56 salió recortado y confuso (el cambio real coincide con la ficha: `as any` a `as never` en un `router.push`).
- **Nivel 2 (programado): REGISTRADO el 2026-12-06 y comprobado en su primera corrida.** La tarea de Windows `ArtRider-bucle-codex` está programada todos los días a las 04:00 (hora de Bogotá, la del equipo) con `-MaxTareas 3 -MaxMinutos 120`, como el usuario de Emilio y **solo si la sesión de Windows está iniciada** (`Interactive only`; también con la pantalla bloqueada; no despierta el equipo, no arranca con batería y se detiene si pasa a batería). La primera vez se registró pegando en PowerShell la línea `schtasks` pensada para `cmd.exe`, que dejó barras literales en la acción; se corrigió con `Set-ScheduledTask` (variante 1b) y `Arguments` ya no las lleva. Confirmado tras la primera corrida real: `LastTaskResult` 0. Si ya hay otra corrida, la nueva se ignora (`IgnoreNew`) y el límite es de 3 h. Qué hace: toma las filas `pendiente` de `docs/COLA.md` (dueño `codex`, `delicado = no`), lanza Codex en un worktree, hace commit por rutas, revisa con Opus y, si la revisión es LIMPIO, abre el PR. Qué no hace: no une nada a `develop` ni a `main` (`-Unir` apagado), no toca pagos, RLS, SQL, Edge Functions, llaves ni auth, y no crea tareas por su cuenta. Se detiene a la primera por límite de uso, tarea rechazada o fuera de alcance, o secreto; con 2 fallos normales; o al agotar los minutos. Cómo parar y desprogramar: `docs/AUTOMATIZACION.md`. **Cola para la corrida del 2026-12-07 a las 04:00:** tres tareas pendientes de accesibilidad, cada una en un archivo distinto (`a11y-map-preview-card`, `a11y-map-boton-lista`, `a11y-nuevo-anuncio-opciones`); `bucle-codex.ps1 -Simular` sale con 0 y elige las tres. `accesibilidad-collapsible` queda «para emilio» (su rama ya tiene un commit sin PR) y espera lote.
- **Primeras corridas reales (2026-12-06):** la primera dejó dos tareas en BLOQUEA falso: la respuesta del revisor venía dentro de un bloque de código y `Get-Veredicto` leyó la valla como última línea (PR #45: el prompt exige texto plano, el lector tolera vallas que envuelven toda la respuesta y, si no hay veredicto, hace un solo reintento y luego BLOQUEA con el motivo «sin veredicto»). La segunda corrida dejó los PR #46, #47 y #48 con revisión LIMPIO; Emilio autorizó unirlos y quedaron unidos (tareas hechas: `tipos-favoritos`, `rutas-nuevo-listing`, `rutas-map-preview`). Una actualización de la cola se perdió por un acceso denegado momentáneo al archivo (PR #49: la lectura y el reemplazo reintentan). Parada a la primera por fuera de alcance, rechazo o secreto: PR #44.
- **Nivel 3 (paralelo): construido en parte, sin activar.** Está la coordinación: ninguna tarea se toma si su alcance o su rama chocan con una activa de cualquier dueño (PR #42). El bucle de Claude **no se construyó**: `docs/propuestas/bucle-claude.md` explica por qué y qué falta.
- **Ciclo continuo (2026-12-06):** unidos el diseño (#58), `probar-emulador.ps1` (#59), `planificar.ps1` y `docs/PLAN.md` (#60) y el ciclo sin unión automática (#61); activar/desactivar y la decisión 21 en el PR de cierre. **Apagado**: nada lo activa salvo `scripts/activar-ciclo.ps1` (A13). La unión automática está en la rama `feat/ciclo-union-b`, sin unir y con hallazgos abiertos; `chore/cola-agregar` (acción `agregar` de `cola.ps1`, que usa `planificar.ps1` para registrar tareas) cambia scripts existentes y se une **después de las 06:00 del 2026-12-07**. El emulador de Android queda en modo web con la RAM actual (hacen falta 3 GB libres). Claude sin supervisión: `docs/propuestas/ciclo-claude-sin-supervision.md`.
- **Cómo se usa y se para:** `docs/AUTOMATIZACION.md`. Decisión registrada: la 20 de `docs/DECISIONES.md`. Plan: `docs/PLAN_niveles-automatizacion.md`.
- **Avisos a Discord:** los envíos reales de `avisar-discord.ps1` funcionaron el 2026-12-06 (bloques 3, 4 y 5), así que alguna de las fuentes del webhook ya está configurada. Los bucles avisan con `-Nivel` info, alerta o parada.
- **Hecho y unido:** 0.1 flujo automático (PR #22, incluye el contenido de los PR #20 y #21). Configuración final aplicada (165 pruebas de candados) y tareas diarias creadas y probadas.
- **0.2 parcial:** pruebas de lógica pura hechas; faltan las de RLS (A4).
- **1.0:** el respaldo antes de cada cambio ya está en `aplicar-sql.ps1` (esquemas `public` y `auth`) y `desplegar-funcion.ps1`. Sin probar contra el servidor real (A3). No cubre Storage ni hace volcados periódicos. Proyecto de desarrollo aparte: sin decidir (A6).
- **1.1:** `client-cancel-booking` figura en producción como v2 (actualizada el 2026-11-25) y su código coincide con `develop`. `provider-respond-booking` v3, misma fecha (código no comparado). La rama `fix/pagos-reembolsos` ya no existe. Diferidos registrados en `docs/PLAN_pagos-reembolsos.md` §9. Falta: pruebas en iPhone (A9).
- **1.2:** SQL y botón «Finalizar» ya estaban en el repo; Ganancias usa la misma regla de fecha (PR #23, unido). Falta confirmar que el SQL está aplicado (A8) y probar en iPhone (A9).
- **1.3 (sin empezar):** antes de programar, revisar el estado desplegado de `kushki-charge` (v7, 2026-11-25).
- **Plan de trabajo:** `docs/PLAN_DE_TRABAJO.md` queda local e ignorado por git (decisión de Emilio).
- **Regla:** antes de unir un PR con archivos en `supabase/migrations`, comprobar A5 y avisar a Emilio.
- **Siguiente paso:** sesión nueva. 1.3 necesita decidir qué pasa con la web al apagar las llaves legacy y pruebas en iPhone. Probar #54 en el iPhone (Home: la barra de categorías sin recortarse y con desplazamiento horizontal). Las dos tareas de Emilio de la cola (`carrito-pantalla-exito`, `realtime-messages-sql`), los ganchos de Codex y la actualización 0.174, el bucle de Claude (`docs/propuestas/bucle-claude.md`) y Notion siguen pendientes. Tras cada corrida: revisar los PR, unirlos con `unir-pr.ps1` y cargar tareas nuevas en la cola (A12).

## Pendientes de Emilio

### A13. Activar el ciclo continuo (cuando quieras)
1. Confirma que el checkout principal está en `develop` y actualizado (`git pull --ff-only`), con `docs\COLA.md` creada. La tarea de las 04:00 ejecuta esos mismos scripts.
2. Ensayo: `powershell -NoProfile -File scripts\ciclo-continuo.ps1 -Simular` y `powershell -NoProfile -File scripts\activar-ciclo.ps1 -Simular`. Esperado: texto de simulación y nada creado.
3. Primera corrida acotada y vigilada, sin tarea programada: `powershell -NoProfile -File scripts\activar-ciclo.ps1 -SinTarea` y luego `powershell -NoProfile -File scripts\ciclo-continuo.ps1 -MaxTareas 1 -MaxMinutos 60`. Esperado: un PR abierto con revisión LIMPIO y un aviso en Discord. Pega aquí qué pasó.
4. Si fue bien: `powershell -NoProfile -File scripts\activar-ciclo.ps1` (desactiva la tarea de las 04:00 y registra `ArtRider-ciclo` a las 22:00). Comprueba con `schtasks /Query /TN "ArtRider-ciclo" /V /FO LIST`.
5. Revertir: `powershell -NoProfile -File scripts\desactivar-ciclo.ps1 -RehabilitarBucle`. Parada de emergencia: crear `docs\PARAR`.
6. Instalar: nada es obligatorio. Para pruebas de emulador con más RAM libre (3 GB) o Maestro (opcional), ver `docs/propuestas/ciclo-continuo.md`.
7. Después de las 06:00 del 2026-12-07: unir la rama `chore/cola-agregar` (revisada LIMPIO) con `scripts\unir-pr.ps1`; sin ella `planificar.ps1` no puede registrar tareas en la cola real.

### A12. Mantener la cola y la corrida nocturna
1. ~~Unir #46, #47 y #48~~ (hecho el 2026-12-06 con autorización de Emilio: revisión Opus LIMPIO, checks en SKIPPED, `verificar.ps1` OK en cada rama, un solo archivo cada uno; filas de la cola en `hecha`). Para unir un PR del bucle en el futuro: comprobar `gh pr checks N`, leer el diff y ejecutar `powershell -NoProfile -File scripts\unir-pr.ps1 -Pr N -Informe docs\informes-locales\<rama con - en vez de />.md -Raiz C:\dev\ArtRider`; si la rama de la tarea sigue abierta en su worktree, `unir-pr.ps1` exige siempre que `HEAD` coincida con la cabeza del PR; si la rama está abierta en su worktree, haz antes `git fetch origin` y `git switch --detach origin/<rama>` (o pasa `-Raiz` con la carpeta del worktree) y al terminar `git switch develop`. Después, la fila a `hecha`: `powershell -NoProfile -File scripts\cola.ps1 -Accion actualizar -Id <id> -Estado hecha`.
2. **Agregar tareas a la cola** (sin esto la corrida de las 04:00 no hace nada): una fila `pendiente` por tarea en `docs\COLA.md` y su ficha en `docs\tareas\` con el formato de `docs\flujo-automatico\PLANTILLA_TAREA.md` (un archivo o muy pocos, diff recomendado de hasta 40 líneas, sin pagos, RLS, SQL, Edge Functions, llaves ni auth).
3. **Comprobar la tarea programada:** `schtasks /Query /TN "ArtRider-bucle-codex" /V /FO LIST` (Logon Mode: Interactive only; Start Time 4:00 AM) y que en `Arguments` de la acción no haya una barra invertida delante de una comilla (`Get-ScheduledTask -TaskName ArtRider-bucle-codex | Select-Object -ExpandProperty Actions`). Tras la primera corrida real, `(Get-ScheduledTaskInfo -TaskName ArtRider-bucle-codex).LastTaskResult` debe ser 0 y `docs\COLA.md` debe haber cambiado. Desprogramar: `schtasks /Delete /TN "ArtRider-bucle-codex" /F`. Parar sin desprogramar: crear `docs\PARAR` (`New-Item -ItemType File docs\PARAR`).
4. **Carpetas sobrantes de los worktrees del bucle:** Git ya dio de baja los cinco worktrees de las corridas (`chore-tipos-favoritos`, `chore-tipos-favoritos-2`, `chore-rutas-nuevo-listing`, `chore-rutas-nuevo-listing-2`, `chore-rutas-map-preview`) y se borraron sus ramas locales y remotas; en `C:\dev\ArtRider-worktrees\` quedan las carpetas con `artrider-mobile\node_modules` (como en A11) y sus archivos `.log`. Dónde: terminal de PowerShell 7. Los `.log` registran el consumo de tokens de Codex de cada tarea; guárdalos si quieres el dato.
```powershell
foreach ($n in 'chore-tipos-favoritos','chore-tipos-favoritos-2','chore-rutas-nuevo-listing','chore-rutas-nuevo-listing-2','chore-rutas-map-preview') {
  Remove-Item -LiteralPath "C:\dev\ArtRider-worktrees\$n" -Recurse -Force
  Remove-Item -LiteralPath "C:\dev\ArtRider-worktrees\$n.log" -Force
  "$n : $(Test-Path "C:\dev\ArtRider-worktrees\$n") $(Test-Path "C:\dev\ArtRider-worktrees\$n.log")"
}
```
Esperado y qué pegar: cinco líneas con `False False`. Revertir: no hace falta (son dependencias y registros).
5. **Webhook de Discord:** los envíos reales funcionan. Opcional: mover el webhook a la variable de usuario `ARTRIDER_DISCORD_WEBHOOK` o a `%USERPROFILE%\.artrider\discord-webhook.txt`. Nunca en el repo ni en chats.
6. **Carpeta sobrante A11** (más abajo).
7. **Notion:** el espacio agotó los bloques gratuitos; los elementos de los PR #34 a #49 no se pueden actualizar sin liberar espacio.
8. **Ganchos de Codex:** revisar los 8 ganchos nuevos que Codex pide confiar y decidir la actualización 0.174 (no está en el repo; pendiente 6 del encargo).
9. **Bucle de Claude:** sin construir; los motivos y los pasos para activarlo están en `docs/propuestas/bucle-claude.md`.
10. **Carpetas sobrantes de la primera corrida nocturna:** Git ya dio de baja los worktrees `chore-splash-sin-any`, `chore-chat-ruta-sin-any` y `fix-categorias-flexshrink` y se borraron sus ramas locales y remotas; quedan sus carpetas (con `node_modules`) y sus `.log` en `C:\dev\ArtRider-worktrees\`. Mismo comando que el punto 4 con esos tres nombres (tokens ya anotados arriba).
Si el bucle se detiene por límite de uso, la tarea queda `parada` y su worktree (en `C:\dev\ArtRider-worktrees\`) y su rama local siguen ahí; `tarea-codex.ps1` no los recrea. Antes de reintentar: revisarlos, quitarlos y volver la fila a `pendiente` con `scripts\cola.ps1 -Accion actualizar -Id <id> -Estado pendiente`.

### A11. Borrar la carpeta sobrante del worktree `fix-mintouch-collapsible`
Git ya lo dio de baja; quedó solo `artrider-mobile\node_modules` y el candado de seguridad no deja a Claude borrarla.
Dónde: terminal de PowerShell 7.
```powershell
Remove-Item -LiteralPath 'C:\dev\ArtRider-worktrees\fix-mintouch-collapsible' -Recurse -Force
Test-Path 'C:\dev\ArtRider-worktrees\fix-mintouch-collapsible'
```
Esperado y qué pegar: `False`. Revertir: no hace falta (son dependencias que se reinstalan).

### A2. Discord (opcional)
Los mensajes directos funcionan. Para dar órdenes en `#artrider-avisos` falta añadir el canal a la lista permitida.

### A3. Supabase real (para poder aplicar SQL y desplegar)
Faltan en este equipo `psql`, `pg_dump`, `pg_restore`.
1. Instalar el cliente de PostgreSQL, versión igual o mayor que la del proyecto: `winget search PostgreSQL`.
2. Crear la variable de usuario `SUPABASE_DB_URL_ARTRIDER` (Dashboard → Connect → Session pooler). No pegarla en chats.
3. `pnpm dlx supabase@latest login`.

Comprobar (terminal nueva): `psql --version`. Revertir: borrar la variable de usuario.

### A4. Volcado de solo esquema (para las pruebas de RLS; requiere A3)
PowerShell, terminal nueva:
```powershell
New-Item -ItemType Directory -Force C:\dev\ArtRider-respaldos
pg_dump --schema-only --no-owner --schema=public --file=C:\dev\ArtRider-respaldos\esquema_public.sql --dbname=$env:SUPABASE_DB_URL_ARTRIDER
(Select-String -Path C:\dev\ArtRider-respaldos\esquema_public.sql -Pattern 'CREATE POLICY').Count
```
Pegar: el número final. Después abrir Docker Desktop. Revertir: borrar el archivo.

### A5. Integración GitHub ↔ Supabase (antes de cualquier PR con migraciones)
Dashboard → Project Settings → Integrations → GitHub: pegar cuál es la rama de producción y si el despliegue automático está activo.

### A6. Decidir
- ¿Quieres un proyecto Supabase de desarrollo aparte (bloque 1.0)?
- `ARTRIDER_CONTEXTO.md` no existe en el repo.

### A8. Confirmar el SQL de pagos y reembolsos (bloque 1.2)
Dónde: Supabase → SQL Editor. Ejecutar **solo** el `SELECT` de verificación (sección «4) Verificación») de `docs/sql/2026-11-24_pagos_reembolsos.sql`, desde `SELECT 'funcion_tiene_validacion'` hasta antes de `COMMIT`. Es de solo lectura. **No ejecutar el archivo completo.**
Esperado: lo indicado al final del archivo (`filas_payment_refunds` puede ser mayor que 1). Si falla porque no existe `payment_refunds`, no está aplicado. Pegar: la tabla de resultados.

### A9. Pruebas en el iPhone (1.1 y 1.2)
1. Partner con reserva activa de fecha futura: «Finalizar» aparece deshabilitado con «Podrás finalizarla desde el…».
2. El día de fin: se puede finalizar y el monto pasa a «Por cobrar».
3. Ganancias: las reservas activas figuran en «Próximos ingresos».
4. Con Kushki en pruebas, los pasos 3 a 6 de `docs/PLAN_pagos-reembolsos.md` §8.

### A10. Cerrar los PR #20 y #21
Su contenido ya está en `develop`. `gh pr close 20` y `gh pr close 21`. Revertir: `gh pr reopen <n>`.

## Deuda anotada
- 99 errores de lint suprimidos en `artrider-mobile/eslint-suppressions.json` (86 `react-hooks/refs`).
- `artrider-mobile/AGENTS.md` apunta a la documentación de Expo v57 y el proyecto usa SDK 58.
- Las reglas globales `~\.claude\rules\ecc` se cargan igual con el plugin desactivado y gastan contexto; valorar excluirlas.
