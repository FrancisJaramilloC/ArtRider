# Automatización: cómo usarla, pararla y desprogramarla

**Estado actual (2026-12-06):** el bucle de Codex está **registrado, con la primera corrida nocturna sin comprobar**: la tarea de Windows `ArtRider-bucle-codex` está programada todos los días a las 04:00 (hora de Bogotá) con `-MaxTareas 3 -MaxMinutos 120`, solo con la sesión de Windows iniciada y con el equipo encendido. Sin filas `pendiente` en la cola no hace nada. Todo lo demás sigue apagado por defecto: ningún script une a `develop` o `main`, y el bucle de Claude no existe. Las reglas están en la decisión 20 de `docs/DECISIONES.md`; el estado y lo que falta para activarla, en `docs/ESTADO.md` (A12).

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

La tarea corre con tu usuario y solo con la sesión de Windows abierta, porque Codex usa su sesión guardada. Registrada y ajustada así: diaria a las 04:00, `Interactive only`, nivel de ejecución limitado, una sola instancia a la vez (`IgnoreNew`) y límite de 3 horas. Corre aunque la pantalla esté bloqueada si la sesión sigue abierta; no despierta el equipo, no arranca con batería y se detiene si el equipo pasa a batería. **Usa la variante 1b (PowerShell) del script, no la línea `schtasks`:** esa línea es solo para `cmd.exe`, y pegada en PowerShell deja barras literales en la acción y la tarea no arranca. Comprueba con `Get-ScheduledTask -TaskName ArtRider-bucle-codex | Select-Object -ExpandProperty Actions`: en `Arguments` no debe haber una barra invertida delante de una comilla. Después de la primera corrida real, `(Get-ScheduledTaskInfo -TaskName ArtRider-bucle-codex).LastTaskResult` debe ser 0. Para probarla sin esperar a las 04:00 usa `scripts\bucle-codex.ps1 -Simular`, no `schtasks /Run` (sería una corrida real).

## Si algo sale raro

- **Revisión BLOQUEA sin hallazgos:** mirar el informe en `docs/informes-locales/`. Si dice «sin veredicto», el revisor no emitió la línea `VEREDICTO` ni tras un reintento; la tarea queda `parada` con ese motivo y cuenta como un fallo.
- **La cola no refleja un PR abierto:** corregir la fila con `scripts\cola.ps1 -Accion actualizar -Id <id> -Estado "en PR"`. La lectura y el reemplazo del archivo ya reintentan unas veces; si el fallo persiste, la fila queda como estaba y hay que corregirla a mano.
- **Tareas candidatas:** un archivo o muy pocos, diff recomendado de hasta 40 líneas (el campo `Limite de diff:` de la ficha lo fija), dentro de `artrider-mobile/src` y sin las capas delicadas de `scripts/tarea-codex.ps1`. Las pruebas unitarias nuevas de `artrider-mobile/scripts` no suelen servir: cada una necesita un script en `package.json`, que Codex no puede tocar.

## Qué no hace

- No une PR, no hace push a `develop` ni a `main`, no toca `.claude/`, `.codex/`, `.github/` ni bloques delicados (pagos, RLS, SQL, Edge Functions, llaves, auth).
- No hay bucle de Claude: ver `docs/propuestas/bucle-claude.md`.
- Los avisos no llevan rutas, llaves, diffs ni texto del modelo.

## Ciclo continuo (sin unión automática)

Pieza nueva, **apagada por defecto**: `scripts/ciclo-continuo.ps1` toma tareas de la cola, las ejecuta con Codex, las revisa de forma cruzada y las deja como PR abierto y revisado. **No une nada**: cada PR lo une Emilio con `scripts\unir-pr.ps1`. Diseño: `docs/propuestas/ciclo-continuo.md`; planificador de bloques: `scripts/planificar.ps1` y `docs/PLAN.md`; prueba en emulador: `scripts/probar-emulador.ps1`.

- **Activar (solo Emilio):** `powershell -NoProfile -File scripts\activar-ciclo.ps1 -Simular` para ver qué haría; sin `-Simular` crea la bandera `docs\informes-locales\CICLO-ACTIVO`, **desactiva** (no borra) la tarea `ArtRider-bucle-codex` y registra `ArtRider-ciclo` (diaria, por defecto a las 22:00, 8 horas). `-SinTarea` solo crea la bandera. Sin la bandera el ciclo no arranca.
- **Desactivar:** `powershell -NoProfile -File scripts\desactivar-ciclo.ps1` (borra la bandera y quita `ArtRider-ciclo`); `-RehabilitarBucle` vuelve a activar la tarea de las 04:00; `-LevantarParada` limpia la parada guardada y `docs\PARAR`.
- **Parar:** crear `docs\PARAR` (como siempre) o borrar la bandera. El ciclo termina la tarea en curso y se detiene.
- **Frenos:** 3 fallos seguidos, tope de 3 PR esperando a Emilio (después espera), límites de uso (30, 60, 120 y 300 minutos por dueño), tarea rechazada, fuera de alcance o con secreto, estado ilegible. Una sola instancia; no arranca si el bucle de Codex corre.
- **Tras un reinicio o una suspensión:** lo que quedó `en curso` sin un ciclo vivo pasa a `parada` y se avisa; nunca se reintenta solo.
- **Consumo:** `docs\informes-locales\consumo-ciclo.csv` (local) con tokens por tarea y dueño.
- **Convivencia:** el ciclo reemplaza a la corrida de las 04:00; no deben estar activos a la vez. La unión automática está **pendiente de revisión** en la rama `feat/ciclo-union-b` (ver `docs/PENDIENTES_UNION_AUTOMATICA.md` en esa rama).
