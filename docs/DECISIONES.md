# Decisiones del flujo de trabajo

Fecha base: 2026-12-01. Repositorio público: aquí no van secretos ni datos de usuarios.

| # | Decisión | Límites |
| --- | --- | --- |
| 1 | Claude Code se encarga de todo, incluido lo delicado. Cambio del 2026-12-01: puede cambiar el Supabase real sin pedir confirmación. | Solo con `aplicar-sql.ps1` (respaldo, transacción, verificación, reversión) y `desplegar-funcion.ps1`. Sigue prohibido: llaves, `db push`/`reset`/`migration repair`, SQL destructivo, cobros reales, ajustes de cuentas, push a `main`/`develop`. Riesgo asumido: plan Free sin backups; el respaldo cubre los esquemas `public` y `auth`, no Storage. |
| 14 | Gancho PreToolUse con Haiku sobre comandos de riesgo. | Complementa a las reglas y al guard; no se documenta qué pasa si falla o expira, así que no es la barrera principal. |
| 2 | Sonnet programa; Opus revisa una vez por bloque. | Máximo 2 rondas. Se omite en bloques de solo documentación. `unir-pr.ps1` solo permite omitirla si el PR cambia únicamente `.md`. |
| 3 | Sesiones cortas, sin `--continue`. | El estado vive en `docs/ESTADO.md`. |
| 4 | Permisos automáticos sin saltarse los bloqueos. | `--permission-mode auto` desde `scripts/iniciar-claude.ps1` (Claude Code ignora `auto` en el `settings.json` del proyecto; ahí queda `acceptEdits`). Nunca `--dangerously-skip-permissions`. |
| 5 | Los candados (`.claude/`) los cambia solo Emilio. | El agente propone en `docs/flujo-automatico/claude/` y Emilio aplica con `scripts/aplicar-config-claude.ps1`. |
| 6 | Se une a `develop` solo con `scripts/unir-pr.ps1`. | Reemplaza la regla anterior «Emilio aprueba cada merge». |
| 7 | Pruebas con `node:test`/`assert` nativos (`artrider-mobile/scripts/test-*.ts`). | Sin dependencias nuevas; cubren lógica pura. Si algún día se prueban componentes, evaluar `jest-expo`. |
| 8 | ESLint explícito en el móvil, con línea base `eslint-suppressions.json`. | 99 errores previos de reglas de React Compiler quedan suprimidos; los nuevos fallan. |
| 9 | Corrida periódica local (`scripts/verificar-periodico.ps1`), no GitHub Actions. | No necesita secretos ni permisos de administrador. Solo corre con el PC encendido. Tarea programada pendiente del «sí» de Emilio. |
| 10 | Discord: carpeta de estado propia `~\.claude\channels\discord-artrider`. | Token por variable de usuario; lista permitida con una sola cuenta. Avisos por webhook, sin modelo. |
| 11 | Plugin `ecc` desactivado solo en este proyecto. | Las reglas globales de `~\.claude\rules\ecc` se siguen cargando; `CLAUDE.md` indica no usar sus agentes. |
| 12 | **rtk y otros filtros de salida: evaluados y descartados por ahora.** | Solo comprimen la salida de Bash, su gancho reescribe comandos y puede chocar con los bloqueos, y para Claude Code solo documentan instalación global. |
| 13 | graphify: no está instalado (solo existe `.graphifyignore` sin versionar). | No duplica trabajo con el explorador. Si se instala, comparar antes de usar ambos. |
| 15 | Codex implementa tareas chicas y acotadas, lanzado con `scripts/tarea-codex.ps1`. | Codex corre fuera de los hooks y de las reglas de `.claude/`: su sandbox limita lo que escribe, no lo que lee. Por eso solo recibe tareas que cumplan `docs/flujo-automatico/PLANTILLA_TAREA.md`, en un worktree aparte (`C:\dev\ArtRider-worktrees\`, sin `.env`), con entorno limpio (sin llaves ni webhooks) y con alcance dentro de `artrider-mobile/src` o `tests`, sin las capas de servicios, contextos, pagos, precios ni checkout. Nunca bloques delicados (pagos, reembolsos, RLS, SQL, Edge Functions, llaves, auth). Sin commit ni push de Codex: el commit por rutas, el revisor, el PR y `unir-pr.ps1` siguen igual. El filtro de palabras y rutas del script es por texto, no una frontera de seguridad. |
| 16 | Los enlaces de Términos y Política dentro de la frase de aceptación en Registro quedan fuera del mínimo de 44 px (`MinTouch`). | Son enlaces dentro de una frase: React Native no permite darles zona táctil propia sin separarlos del párrafo y cambiar el diseño, y WCAG 2.2 exceptúa ese caso. Registro es la pantalla de alta de cuentas, así que no se toca por un ajuste menor. Si se quiere cumplir 44 px, va como parte de un rediseño de Registro con prueba en iPhone. |
| 17 | Revisión cruzada entre IAs. Lo que escribe Codex lo revisa el `revisor` de Claude (Opus). Lo que escribe Claude pasa antes por el `revisor` de Codex (`.codex/agents/revisor.toml`, Astra, esfuerzo medio). | Amplía la 2. Mientras no haya cupo de Claude, un PR sin bloques delicados puede unirse con el informe del `revisor` de Codex más la lectura del diff por Emilio. Los bloques delicados (pagos, reembolsos, RLS, SQL, Edge Functions, llaves, auth) siguen exigiendo `planificador-critico` y el `revisor` Opus. El informe debe terminar en `VEREDICTO: LIMPIO` para `unir-pr.ps1`. |
| 18 | Codex también recibe tareas grandes no delicadas, partidas en tramos con `docs/flujo-automatico/PLANTILLA_TAREA_GRANDE.md`. Modelo principal Sol (`gpt-6.2-sol`); el agente `asesor` (Astra, esfuerzo medio) se consulta antes y después de toda tarea de más de 3 archivos. | Amplía la 15, con las mismas capas prohibidas. Cada tramo es un commit de máximo 300 líneas cambiadas (lo comprueba `scripts/tarea-codex.ps1`), con archivos nuevos solo los listados, sin tocar `package.json` ni `pnpm-lock.yaml` y con pruebas primero. `.codex/config.toml` y `.codex/agents/` van en el repo para que los worktrees los tengan. |

## Límites que no se pueden garantizar

- Las reglas de denegar cubren las formas habituales de un comando; no son una frontera de seguridad. Un script o un programa que abra archivos por su cuenta puede esquivarlas. Los hooks cubren más casos, pero no miran dentro de scripts.
- El revisor tiene Bash: «solo lectura» lo imponen sus instrucciones y los mismos candados, no la lista de herramientas.
- `unir-pr.ps1`, `aplicar-sql.ps1` y `desplegar-funcion.ps1` ejecutan por dentro lo que está prohibido directo: su seguridad depende de que no se alteren, .
- El filtro de SQL destructivo es por texto (DROP de datos, TRUNCATE, `DELETE`/`UPDATE` sin `WHERE`, SQL dinámico): un `WHERE` demasiado amplio o una función que borre al llamarse pasan.
- El bloqueo de secretos y de procesos hijos también es por texto. Un programa que lea el entorno por su cuenta puede esquivarlo, porque las variables de usuario están en el proceso de Claude.
- Los scripts del flujo y la carpeta de respaldos quedan protegidos al aplicar la configuración; desde entonces solo Emilio cambia esos scripts.
