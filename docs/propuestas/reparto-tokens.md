# Reparto de consumo entre Claude y Codex

Propuesta, no decision. Fecha: 2026-12-06. Datos reales de las corridas del bucle de Codex y de los revisores.

## Datos medidos

| Pieza | Consumo medido |
| --- | --- |
| Codex, una tarea chica (1 archivo, diff de 2 a 5 lineas) | 39.000 a 53.000 tokens (7 corridas, media cercana a 46.000; sale de "tokens used" en el log de cada tarea) |
| Revisor Opus, una ronda sobre un diff chico | cerca de 40.000 tokens |
| Revisor ligero (Sonnet), una ronda sobre un diff chico | cerca de 29.000 tokens |

Lectura: con diffs de 2 a 5 lineas el costo es casi todo contexto fijo (leer ficha, repo y reglas), no el cambio. Una tarea chica cuesta unos 85.000 a 90.000 tokens entre Codex y su revisor Opus, sea cual sea el tamano del diff.

## Reparto propuesto

| Trabajo | Quien | Por que |
| --- | --- | --- |
| Tareas acotadas de `docs/tareas/` en `artrider-mobile/src` (un archivo o muy pocos, diff hasta 40 lineas): tipos, `as any`, objetivos tactiles, accesibilidad, estilos | Codex (bucle nocturno) | Gasta cupo de OpenAI, no de Claude; deja PR abierto sin unir |
| Revision de lo que escribe Codex | Claude Opus (`revisor`) | Decision 17: revisa quien no escribio |
| Revision de lo que escribe Claude Sonnet, solo interfaz, textos, pruebas o docs, diff hasta 200 lineas | Revisor ligero (Sonnet) | Cerca de 25 % menos de tokens que Opus |
| Logica de negocio, servicios, contextos | Claude Sonnet escribe, `revisor` Opus revisa | Errores aqui cuestan dinero real |
| Pagos, reembolsos, RLS, SQL, Edge Functions, llaves, auth | Solo Claude (Opus) y Emilio | Nunca Codex; plan critico y reversion antes de programar |
| Exploracion de carpetas grandes | `explorador` (Haiku) | Barato y solo lectura |

Regla practica para el revisor de las tareas de Codex: ahora todas pasan por Opus. Si el diff es menor de 20 lineas, no toca logica y verificar.ps1 da OK, el `revisor-ligero` basta; Opus queda para lo demas. Esto exige cambiar la decision 19 (que manda lo de Codex a Opus), la linea de CLAUDE.md que la repite y aclarar la 17 (que sigue vigente cuando no hay cupo de Claude). Emilio decide; no se cambia en este PR.

## Evitar que dos sesiones se pisen

- Un dueno por zona (`art-rider/`, `artrider-mobile/`, `supabase/`) y una rama por bloque, siempre desde `develop` actualizado.
- Las fichas de la cola no pueden compartir archivos; `cola.ps1 -RaizFichas` ya rechaza tareas cuyo alcance choca con otra activa.
- El bucle usa el mutex `Global\ArtRider-bucle-codex` y el candado de `COLA.md`: dos bucles a la vez no pueden correr.
- Una sesion de Claude no toca `docs/COLA.md` ni crea worktrees mientras corre el bucle nocturno (02:00): solo lee. Para pausar, crear `docs\PARAR`.
- Las tareas de Codex y las de Claude no deben tocar los mismos archivos el mismo dia.

## Que funciona y que no

- Funciona: bucle de Codex hasta PR abierto (3 PR LIMPIO en la ultima corrida real), revisor Opus automatico, cola local con candado, aviso a Discord, parada a la primera por limite o seguridad.
- Funciona: tarea programada `ArtRider-bucle-codex`; el ensayo en el entorno sin terminal (codex, claude, gh, git, node, pnpm, webhook) dio OK.
- No esta construido: el bucle de Claude (`docs/propuestas/bucle-claude.md`). Hoy Claude trabaja con sesion humana; la cola con dueno `claude` no tiene quien la consuma de noche.
- No funciona aun: reparto automatico por consumo. El bucle toma tareas por orden, sin mirar cupo restante.
- Union de PR: sigue manual (`unir-pr.ps1`); el bucle nunca une.

## Plugin codex-plugin-cc (version 1.0.6 instalada)

- Expone `/codex:review`, `/codex:adversarial-review`, `/codex:rescue`, `/codex:setup`, `/codex:status`, `/codex:result`, `/codex:cancel`, `/codex:transfer` y un subagente `codex-rescue`.
- Ganchos: SessionStart y SessionEnd (5 s) y un gancho Stop de revision (hasta 900 s) que solo actua si se activa `stopReviewGate` con `/codex:setup`; por defecto esta apagado.
- `review`, `adversarial-review`, `cancel`, `result`, `status` y `transfer` tienen `disable-model-invocation`; `rescue` no, y puede escribir codigo. Decision del repo: usar solo review y adversarial-review, nunca rescue para escribir.
- Para la corrida nocturna no sirve: son comandos de sesion interactiva de Claude Code. El bucle usa `codex exec` directo (sandbox `workspace-write`, sin aprobaciones). No cambiar.
- Uso razonable de dia: `/codex:review` como primera limpieza antes del `revisor` Opus, como ya dice CLAUDE.md. Mantener apagado el gancho Stop.
