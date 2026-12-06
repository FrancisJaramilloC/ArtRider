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
