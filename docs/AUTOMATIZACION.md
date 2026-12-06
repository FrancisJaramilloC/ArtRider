# Automatización: cómo usarla, pararla y desprogramarla

**Estado actual (2026-12-06):** el bucle de Codex está **activo**: la tarea de Windows `ArtRider-bucle-codex` corre todos los días a las 02:00 (hora de Bogotá) con `-MaxTareas 3 -MaxMinutos 120`, solo con la sesión de Windows iniciada y con el equipo encendido. Sin filas `pendiente` en la cola no hace nada. Todo lo demás sigue apagado por defecto: ningún script une a `develop` o `main`, y el bucle de Claude no existe. Las reglas están en la decisión 20 de `docs/DECISIONES.md`; el estado y lo que falta para activarla, en `docs/ESTADO.md` (A12).

## Piezas

- `docs/COLA.md` (local, ignorada por git): una fila por tarea. Se crea copiando `docs/COLA.plantilla.md`. Cada fila apunta a una ficha en `docs/tareas/`.
- `scripts/cola.ps1`: consulta y actualiza la cola (`-Accion listar|siguiente|tomar|actualizar`).
- `scripts/bucle-codex.ps1`: toma tareas de Codex, las ejecuta, las revisa con Opus y, si la revisión es LIMPIO, las deja en un PR abierto. No une.
- `scripts/programar-nocturno.ps1`: imprime los comandos para programar y desprogramar la corrida nocturna. No registra nada.
- `scripts/avisar-discord.ps1`: avisos con `-Nivel info|alerta|parada` y `-Simular`.

## Usarla

1. Crear `docs/COLA.md` y las fichas (ver `docs/flujo-automatico/PLANTILLA_TAREA.md`).
2. Ensayo, sin escribir ni llamar modelos: `powershell -NoProfile -File scripts\bucle-codex.ps1 -Simular`.
3. Corrida supervisada: `powershell -NoProfile -File scripts\bucle-codex.ps1 -MaxTareas 1`.
4. Revisar el PR que dejó y unirlo a mano: `powershell -NoProfile -File scripts\unir-pr.ps1 -Pr N -Informe <archivo> -Raiz C:\dev\ArtRider`.

Opciones: `-MaxTareas` (1 a 3, por defecto 3) y `-MaxMinutos` (5 a 600, por defecto 120). Salida: 0 normal, 1 no pudo arrancar, 2 paro por 2 fallos o por parada de seguridad (fuera de alcance, rechazo o secreto), 3 paro por límite de uso.

## Pararla

- **Interruptor:** crear el archivo `docs/PARAR` (`New-Item -ItemType File docs\PARAR`). Mientras exista, ningún bucle toma tareas nuevas. Para reanudar, borrarlo.
- **Corrida en marcha:** cerrar la ventana o pulsar Ctrl+C. Una tarea que quede `en curso` en la cola se corrige a mano (`scripts\cola.ps1 -Accion actualizar -Id <id> -Estado parada`).
- El bucle también se detiene solo: a la primera por límite de uso, tarea rechazada o fuera de alcance, o secreto en la ficha o en el diff (la tarea queda `parada`, sale un aviso de nivel parada y no se toma otra); con 2 fallos normales (verificación, revisión BLOQUEA, publicación); o al agotar `-MaxMinutos`. Las filas delicadas nunca se toman.
- Tras un límite de uso, la tarea queda `parada` y su worktree (en `C:\dev\ArtRider-worktrees\`) y su rama local siguen ahí. Antes de reintentar: revisarlos, quitar el worktree (`git worktree remove`) y la rama local, y volver la fila a `pendiente` con `scripts\cola.ps1 -Accion actualizar -Id <id> -Estado pendiente`.

## Programarla y desprogramarla

1. `powershell -NoProfile -File scripts\programar-nocturno.ps1 -Hora 02:30` imprime los comandos. Ejecutar solo el de `schtasks /Create` o el de `Register-ScheduledTask`, después de 2 corridas supervisadas.
2. Comprobar: `schtasks /Query /TN "ArtRider-bucle-codex"`.
3. Desprogramar: `schtasks /Delete /TN "ArtRider-bucle-codex" /F` o `Unregister-ScheduledTask -TaskName 'ArtRider-bucle-codex' -Confirm:$false`.

La tarea corre con tu usuario y solo con la sesión de Windows abierta, porque Codex usa su sesión guardada. Registrada con `schtasks /Create ... /SC DAILY /ST 02:00 /IT` (`Interactive only`, nivel de ejecución limitado), una sola instancia a la vez (`IgnoreNew`) y límite de 3 horas. No despierta el equipo ni arranca con batería. Para probarla sin esperar a las 02:00 usa `scripts\bucle-codex.ps1 -Simular`, no `schtasks /Run` (sería una corrida real).

## Si algo sale raro

- **Revisión BLOQUEA sin hallazgos:** mirar el informe en `docs/informes-locales/`. Si dice «sin veredicto», el revisor no emitió la línea `VEREDICTO` ni tras un reintento; la tarea queda `parada` con ese motivo y cuenta como un fallo.
- **La cola no refleja un PR abierto:** corregir la fila con `scripts\cola.ps1 -Accion actualizar -Id <id> -Estado "en PR"`. La lectura y el reemplazo del archivo ya reintentan unas veces; si el fallo persiste, la fila queda como estaba y hay que corregirla a mano.
- **Tareas candidatas:** un archivo o muy pocos, diff de hasta 40 líneas, dentro de `artrider-mobile/src` y sin las capas delicadas de `scripts/tarea-codex.ps1`. Las pruebas unitarias de `artrider-mobile/scripts` no sirven: exigen tocar `package.json`.

## Qué no hace

- No une PR, no hace push a `develop` ni a `main`, no toca `.claude/`, `.codex/`, `.github/` ni bloques delicados (pagos, RLS, SQL, Edge Functions, llaves, auth).
- No hay bucle de Claude: ver `docs/propuestas/bucle-claude.md`.
- Los avisos no llevan rutas, llaves, diffs ni texto del modelo.
