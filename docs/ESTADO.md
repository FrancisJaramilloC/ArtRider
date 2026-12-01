# Estado

Actualizado: 2026-12-01. Repositorio público: sin secretos ni datos de usuarios.

- **Rama:** `chore/flujo-automatico` (encima de `chore/agentes-claude`, PR #21; incluye `docs/reglas-agentes`, PR #20).
- **Bloques hechos:** ninguno unido. 0.1 revisado (ronda 2 de Opus: LIMPIO; sus cuatro menores, corregidos después), PR abierto. 0.2 parcial: pruebas de lógica pura hechas; faltan las de RLS (dependen de A4).
- **Configuración:** segunda versión aplicada por Emilio (A1 hecho): 165 pruebas de candados pasan y `ecc` figura desactivado.
- **Plan de trabajo:** `docs/PLAN_DE_TRABAJO.md` queda local e ignorado por git (decisión de Emilio).
- **Siguiente paso:** unir el PR #22 → tareas A7 → bloques 1.0, 1.1 y 1.2.
- **Regla:** antes de unir un PR con archivos en `supabase/migrations`, comprobar A5 y avisar a Emilio.

## Pendientes de Emilio

### A1. Aplicar la segunda versión de la configuración (bloquea la unión del montaje)
Dónde: PowerShell en `C:\dev\ArtRider`, rama `chore/flujo-automatico`.
```powershell
powershell -ExecutionPolicy Bypass -File scripts\aplicar-config-claude.ps1
powershell -ExecutionPolicy Bypass -File scripts\iniciar-claude.ps1
```
Comprobar: «fail 0» y «Aplicado». Pegar: las últimas 15 líneas del primero.
Revertir: `git restore .claude; Remove-Item -Recurse .claude\agents`
Efecto: desactiva el plugin `ecc` (estaba activo, v2.2.3, alcance usuario) solo en este proyecto. Verificar luego con `claude plugin list` dentro del repo.

### A2. Discord
Comprobar el bot: `iniciar-claude.ps1 -Comprobar` (debe decir «ArtRider Bot» y 1 cuenta; confirmar que es la tuya), luego mensaje directo «ping». Para dar órdenes en `#artrider-avisos` falta añadir el canal a la lista; hoy solo mensajes directos.

### A3. Supabase real (para que el agente pueda aplicar y desplegar)
1. Instalar el cliente de PostgreSQL (`psql`, `pg_dump`, `pg_restore`), de versión igual o mayor que la del proyecto: `winget search PostgreSQL`.
2. Crear la variable de usuario `SUPABASE_DB_URL_ARTRIDER` con la cadena de conexión (Dashboard → Connect → Session pooler). No pegarla en chats.
3. `pnpm dlx supabase@latest login` en PowerShell.
Revertir: borrar la variable de usuario.

### A4. Pruebas de RLS (bloque 0.2)
Abrir Docker Desktop. El repo no tiene el esquema de la base: hace falta el volcado de solo esquema del bloque 1.0.

### A5. Comprobar la integración GitHub ↔ Supabase
Los PR muestran el check «Supabase Preview». Dashboard → Project Settings → Integrations → GitHub: pegar cuál es la rama de producción y si el despliegue automático está activo. Si lo está, unir a esa rama despliega solo.

### A6. Decidir
- `docs/PLAN_DE_TRABAJO.md` no está versionado: el repo es público y describe fallos abiertos. ¿Se versiona, se recorta o el repo pasa a privado (lo hace Francisco)?
- Tarea diaria de consumo y corrida periódica (A7): responder «sí».
- `ARTRIDER_CONTEXTO.md` no existe en el repo.

### A7. Tareas programadas (esperan «sí»; desde `develop`, tras unir el montaje)
```powershell
schtasks /Create /TN "ArtRider uso" /SC DAILY /ST 21:00 /TR "powershell -NoProfile -ExecutionPolicy Bypass -File C:\dev\ArtRider\scripts\uso.ps1"
schtasks /Create /TN "ArtRider verificar" /SC DAILY /ST 13:00 /TR "powershell -NoProfile -ExecutionPolicy Bypass -File C:\dev\ArtRider\scripts\verificar-periodico.ps1"
```
Comprobar: `schtasks /Run /TN "ArtRider uso"` y ver el mensaje en Discord. Revertir: `schtasks /Delete /TN "<nombre>" /F`.

## Deuda anotada
- 99 errores de lint suprimidos en `artrider-mobile/eslint-suppressions.json` (86 `react-hooks/refs`).
- `artrider-mobile/AGENTS.md` apunta a la documentación de Expo v57 y el proyecto usa SDK 58.
- Las reglas globales `~\.claude\rules\ecc` se cargan igual con el plugin desactivado y gastan contexto; valorar excluirlas.
