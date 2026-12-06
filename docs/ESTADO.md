# Estado

Actualizado: 2026-12-06. Repositorio público: sin secretos ni datos de usuarios.

- **Flujo de agentes:** PR #28 (lanzador de Codex), #30 (`programador` y `revisor-ligero`) y #31 (endurecimiento del lanzador) unidos. Agentes instalados, sin ejecutar todavía (comprobar en `/agents`).
- **Pendientes del flujo:** ~~primer lanzamiento real de Codex~~ (hecho: `tarea-codex.ps1` ya se ejecutó de verdad; `mintouch-collapsible` unida en el PR #35); `unir-pr.ps1` necesita `-Raiz` con `powershell -File` en PowerShell 5.1; comentario antiguo sobre alcances en `scripts/tarea-codex.ps1`; hallazgos menores de la revisión del #28; usar `origin/develop` en los revisores; tildes y formato de «Subagentes» y «Modelo» en `CLAUDE.md`; registrar como decisión el agente `programador` y la elección de modelo.
- **Bug de PowerShell 5.1 (PR #34, corregido):** `Select-Object -First 1` sobre `git rev-parse` dejaba `$LASTEXITCODE` en -1 y el lanzador paraba al leer el HEAD base. Sin prueba automática para `scripts/`.
- **Notion:** sin actualizar para los PR #34 y #35 (el espacio agotó los bloques gratuitos).
- **Nivel 2 (programado): construido, sin activar.** Unidos los PR #37 (cola y candados), #38 (`revisar-rama.ps1` y `publicar-rama.ps1`), #40 (`avisar-discord.ps1` con niveles y `-Simular`), #41 (`bucle-codex.ps1` y `programar-nocturno.ps1`; corrige los dos hallazgos medios del #38) y #42. El bucle toma tareas de `docs/COLA.md`, llega hasta PR abierto y no une. Nada está registrado en el Programador de tareas ni se ha lanzado con Codex real.
- **Nivel 3 (paralelo): construido en parte, sin activar.** Está la coordinación: ninguna tarea se toma si su alcance o su rama chocan con una activa de cualquier dueño (PR #42). El bucle de Claude **no se construyó**: `docs/propuestas/bucle-claude.md` explica por qué y qué falta.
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
- **Siguiente paso:** sesión nueva. 1.3 necesita decidir qué pasa con la web al apagar las llaves legacy y pruebas en iPhone. Para activar el nivel 2, ver A12. Pendiente 6 del encargo (no está en el repo) sin hacer: revisar los 8 ganchos nuevos que Codex pide confiar y decidir la actualización 0.174.

## Pendientes de Emilio

### A12. Activar el nivel 2 (nada de esto se hace solo)
Lo que falta, en orden. Detalle de uso en `docs/AUTOMATIZACION.md`.
1. **Webhook de Discord:** los envíos reales ya funcionan. Opcional: mover el webhook a la variable de usuario `ARTRIDER_DISCORD_WEBHOOK` (o a `%USERPROFILE%\.artrider\discord-webhook.txt`). Nunca en el repo ni en chats.
2. **Cola local:** copiar `docs\COLA.plantilla.md` a `docs\COLA.md` y escribir una fila por tarea, con su ficha en `docs\tareas\` (formato de `docs\flujo-automatico\PLANTILLA_TAREA.md`). Dueño `codex`, `delicado = no`.
3. **Dos corridas supervisadas:** `powershell -NoProfile -File scripts\bucle-codex.ps1 -Simular` y después `scripts\bucle-codex.ps1 -MaxTareas 1`, con Emilio mirando. Revisar el PR que deja y unirlo a mano con `scripts\unir-pr.ps1`. Repetir una vez más. `codex` debe tener la sesión guardada (`codex login`).
4. **Registrar la tarea programada (solo después del paso 3):** `powershell -NoProfile -File scripts\programar-nocturno.ps1 -Hora 02:30` imprime los comandos; Emilio ejecuta el que prefiera. Para quitarla, el mismo script imprime los comandos de `schtasks /Delete` y `Unregister-ScheduledTask`.
5. **Carpeta sobrante A11** (más abajo).
6. **Notion:** el espacio agotó los bloques gratuitos; sin liberar espacio no se pueden actualizar los elementos de los PR #34 a #42.
Comprobar: `schtasks /Query /TN "ArtRider-bucle-codex"` debe mostrar la tarea tras el paso 4, y `docs\COLA.md` debe cambiar de estado fila por fila. Revertir: desprogramar la tarea y borrar `docs\COLA.md`.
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
