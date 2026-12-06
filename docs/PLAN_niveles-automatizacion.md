# Plan: niveles 2 y 3 de automatización

Fecha: 2026-12-05. Todo queda apagado por defecto: nada se registra ni se activa solo.

## Reglas de diseño

- Interruptor `docs/PARAR`; una sola instancia por script; una tarea la toma un solo bucle.
- Ningún script une a `develop` ni a `main`: se llega a rama publicada, PR abierto e informe.
- `-Simular` no escribe ni llama a modelos. Todo corre en Windows PowerShell 5.1 y en PowerShell 7.
- Sin secretos en el repo; los avisos no llevan rutas, llaves ni diffs.

## Bloques

| # | Rama | Contenido | Depende de |
| --- | --- | --- | --- |
| 1 | `feat/cola-y-avisos` | Plantilla de cola, `cola.ps1` y funciones; propuesta para `avisar-discord.ps1` | — |
| 2 | `feat/publicar-y-revisar` | `publicar-rama.ps1`, `revisar-rama.ps1` | — |
| 3 | `feat/bucle-codex` | `bucle-codex.ps1`, `programar-nocturno.ps1` | 1 y 2 unidos |
| 4 | `feat/bucle-claude-paralelo` | `bucle-claude.ps1` o propuesta | 3; falta el final del encargo |

## Limitaciones conocidas

- `scripts/avisar-discord.ps1` lo cambia solo Emilio: ver `docs/propuestas/avisar-discord.md`.
- El código de `scripts/` lo escribe la sesión principal: el agente `programador` solo cubre `artrider-mobile/src` y `tests`.

## Reversión

Cada bloque es un PR unido con squash: se deshace con `git revert` del commit en una rama nueva.

## Bloque 3: bucle de Codex (2026-12-06)

- Corrige antes los dos hallazgos medios del PR #38: la ficha de `-Tarea` pasa por el detector de secretos y el informe local no guarda la respuesta del modelo sin limpiar.
- `scripts/bucle-codex.ps1`: toma de la cola la primera tarea `pendiente` con dueño `codex` y no delicada, la ejecuta con `tarea-codex.ps1`, hace el commit por rutas explícitas en el worktree, la revisa con `revisar-rama.ps1` y solo si da LIMPIO la publica con `publicar-rama.ps1`. Actualiza la cola y avisa por Discord. Termina en PR abierto: no une.
- `-Unir` existe pero está apagado: si se pasa, el bucle se detiene. La unión la hace Emilio con `unir-pr.ps1`.
- `scripts/programar-nocturno.ps1`: solo imprime los comandos para programar y desprogramar. No registra nada.
- Todo en `-Simular` sin escribir ni llamar modelos; pruebas en `scripts/pruebas/probar-bucle.ps1`, en 5.1 y en 7.
- Reversión: `git revert` del commit de squash del PR.

## Bloque 4: coordinación y bucle de Claude (2026-12-06)

- Se construye la coordinación: la toma de tareas comprueba, dentro del candado de la cola, que el alcance y la rama no choquen con ninguna tarea activa de cualquier dueño (`-RaizFichas`). Pruebas en `scripts/pruebas/probar-coordinacion.ps1`.
- `bucle-claude.ps1` no se implementa: la razón y los pasos para activarlo están en `docs/propuestas/bucle-claude.md`.
- Reversión: `git revert` del commit de squash del PR.
