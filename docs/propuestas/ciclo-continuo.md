# Ciclo continuo de desarrollo (Claude + Codex)

Propuesta de diseno. Fecha: 2026-12-06. Estado: **nada de esto esta activo**; el ciclo se construye apagado y solo Emilio lo activa (decision 21, ver `docs/DECISIONES.md`). Repositorio publico: sin secretos ni datos de usuarios.

Base: decisiones 15 a 20, `docs/propuestas/reparto-tokens.md` y `docs/propuestas/bucle-claude.md`. Lo que ya existe y se reutiliza: `cola.ps1`, `tarea-codex.ps1`, `revisar-rama.ps1`, `publicar-rama.ps1`, `unir-pr.ps1`, `verificar.ps1`, `avisar-discord.ps1` y el motor `Invoke-UnaTareaBucle` de `scripts/lib/`.

## 1. Arquitectura

```
docs/PLAN.md (bloques) --planificar.ps1--> fichas docs/tareas/*.md + filas en docs/COLA.md (via cola.ps1 agregar)
                                                  |
        +-----------------------------------------+------------------------------------+
        | carril Codex (ciclo-continuo.ps1)                  carril Claude (sesion de Emilio o bucle-claude)
        | tomar -> tarea-codex -> commit -> verificar        tomar -> programar -> commit -> verificar
        | -> revisor Claude (Opus)                           -> revisor Codex (solo lectura)
        +-----------------------------------------+------------------------------------+
                                                  v
                       cerrojo de union (Global\ArtRider-union): de uno en uno
                       condiciones de union -> unir-pr.ps1 -> develop sano? -> siguiente
                                                  v
                       cierre de bloque -> aviso Discord info -> bloques independientes
```

- **Planificador** (`scripts/planificar.ps1`): convierte un bloque de `docs/PLAN.md` en fichas pequenas (un archivo o muy pocos, diff de hasta 40 lineas, alcance explicito, sin capas delicadas) y las registra en la cola. Lo delicado queda como fila `emilio`. No inventa relleno: si un bloque no tiene trabajo seguro y pequeno, lo dice y no crea nada.
- **Cola** (`docs/COLA.md`, local): sigue siendo la fuente de verdad, con su candado. Una sola tabla de 7 columnas; **no se agregan columnas** (el lector actual las rechaza). Los campos nuevos viven en la ficha, que ya lleva `Alcance:`:

  | Campo de la ficha | Para que |
  | --- | --- |
  | `Bloque: B03` | agrupa tareas; el cierre del bloque se da cuando todas sus filas estan `hecha` |
  | `Depende de: id1, id2` | no se toma hasta que todas esten `hecha` |
  | `Riesgo: bajo\|medio` | `medio` no se une solo (ver 3) |
  | `Alcance:` / `Archivos nuevos permitidos:` | ya existen; evitan que dos tareas se pisen |
  | `Limite de diff:` | ya existe; tope del diff para la union (maximo 40 en tareas del planificador) |

  El dueno (`codex`, `claude`, `emilio`) y `delicado` ya son columnas. Las notas llevan `bloque Bxx` para verlo en `cola.ps1 -Accion listar`.
- **Orquestador** (`scripts/ciclo-continuo.ps1`): un proceso, una instancia, apagado por defecto. Repite: elegir tarea elegible -> ejecutarla -> probar -> revisar -> unir (si todo se cumple) -> comprobar develop -> registrar consumo -> siguiente. Los pasos son bloques inyectables (como en `bucle-funciones.ps1`), por eso se prueba entero sin modelos, GitHub ni Discord.
- **Carril de Claude:** ver seccion 7 y `docs/propuestas/bucle-claude.md`. Si no se puede lanzar sin supervision con los candados de `.claude/` puestos, Claude trabaja la cola (dueno `claude`) solo en las sesiones que Emilio tenga abiertas; el ciclo de Codex sigue sin el. Ambos carriles comparten cola, alcance y cerrojo de union.
- **Revision cruzada (decision 17):** lo de Codex lo revisa el `revisor` Opus (`revisar-rama.ps1 -Autor codex`). Lo de Claude lo revisa Codex en solo lectura (`scripts/ciclo/revisar-con-codex.ps1`, `codex exec` con sandbox de solo lectura; `/codex:review` es interactivo y no sirve sin sesion).
- **Avisos:** `avisar-discord.ps1` con `-Nivel info` (bloque cerrado, listo para probar en iPhone), `alerta` (fallo, limite de uso) y `parada` (el ciclo se detuvo). Nunca llevan rutas, llaves ni diffs.

## 2. Estados y flujo de una tarea

`pendiente -> en curso -> lista para revision -> en PR -> hecha`; cualquier fallo termina en `parada` con una nota corta, nunca queda `en curso` sin dueno vivo. Fallos que entran del iPhone: Emilio los reporta y se agregan como tareas de correccion (`fix/...`, bloque del que vienen) con `planificar.ps1 -Correccion`.

## 3. Condiciones para unir solo (TODAS)

1. Veredicto `VEREDICTO: LIMPIO` del revisor que corresponde (informe local).
2. `verificar.ps1` en verde sobre el checkout de la rama y pruebas de la tarea pasando (si el emulador esta montado y la ficha lo pide, `probar-emulador.ps1`).
3. Fila con `delicado = no`, dueno `codex` o `claude`, y archivos fuera de las capas delicadas (`$CapasDelicadas`), `.claude/`, `.codex/`, `.github/`, `scripts/`, `package.json` y `pnpm-lock.yaml`. Lo que toque `scripts/` o la configuracion nunca se une solo.
4. Diff dentro de `Limite de diff:` de su ficha.
5. Sin secreto en la ficha ni en el diff.
6. `Riesgo: bajo`.
7. Develop sano justo antes (el ultimo chequeo de develop fue verde) y topes del dia no agotados.
8. La bandera de union del ciclo esta encendida (`-Unir`; apagada por defecto).
9. Se une con `scripts/unir-pr.ps1 -Raiz` (squash, rama borrada). Despues: `git fetch`, develop se verifica en un worktree propio (`C:\dev\ArtRider-worktrees\_ciclo-develop`, detached en `origin/develop`), nunca en el checkout de Emilio. Rojo => parada.

## 4. Topes y frenos de seguridad

Todos configurables como parametros (valor por defecto entre parentesis).

- Maximo de PR unidos por dia (6) y por corrida (3); maximo de tareas por corrida; tiempo maximo por tarea (30 min, el del motor).
- **Parada total** (`-Nivel parada`, no toma nada mas hasta que Emilio la levante borrando `docs\PARAR` o el archivo de parada del ciclo):
  - develop queda en rojo tras una union;
  - 3 fallos seguidos (una tarea unida los reinicia);
  - una reversion (un commit `Revert` en develop hecho por el ciclo, o Emilio crea `docs\REVERTIDO`);
  - secreto en una ficha o un diff;
  - tarea delicada o fuera de alcance que llego a ejecutarse (rechazada por `tarea-codex.ps1`);
  - `docs\PARAR` (revisado antes de cada tarea y antes de cada union);
  - tope de unidos del dia (esta es una pausa hasta el dia siguiente, no una parada de seguridad).
- El ciclo nunca hace push a `main` ni `develop`, ni toca llaves, cuentas, SQL, Edge Functions, cobros. La unica via de union es `unir-pr.ps1`.

## 5. Limite de uso de Claude y de Codex

- Se detecta con lo que ya hay: `Resolve-ResultadoTarea` (Codex, solo cuando `TAREA: FALLO`) y el codigo 3 de `revisar-rama.ps1` (Claude) mas `Test-LimiteUso`. El motivo exacto del mensaje real no se ha podido comprobar (ver seccion 9).
- Estado local `docs/informes-locales/ciclo-estado.json`: por dueno, `reanudar_despues` y `fallos_de_limite`. Al detectar limite: se espera 30 min la primera vez, 60, 120, y 300 como maximo; cada reintento es una sola tarea de prueba, barata.
- **Si se agota uno, el otro sigue con lo suyo.** Codex agotado: el ciclo sigue con revisiones y uniones pendientes y con tareas `claude` si el carril de Claude existe. Claude agotado: Codex puede seguir produciendo hasta 3 tareas `lista para revision` (no se unen sin revision cruzada) y despues espera; reintenta al cumplirse `reanudar_despues`.
- Nada se une sin su revisor: no se sustituye a Claude por Codex para revisar a Codex.

## 6. Que las tareas no se pisen

- Cola con candado de archivo y `Invoke-TomarTarea -RaizFichas`: una tarea no se toma si su rama o su alcance chocan con una activa (en curso, lista para revision, en PR) de cualquier dueno.
- El planificador no crea dos tareas pendientes con alcances solapados dentro de un bloque; la dependencia las ordena (`Depende de`).
- Mutex de instancia (`Global\ArtRider-ciclo-continuo`) y, al arrancar, negativa si `Global\ArtRider-bucle-codex` esta tomado. Mutex `Global\ArtRider-union` para unir de uno en uno entre carriles.
- Una sesion interactiva de Claude no edita `docs/COLA.md` a mano ni crea worktrees del ciclo; solo `cola.ps1`.

## 7. Suspension y reinicio del PC (reanudacion segura)

- El ciclo escribe un latido (`docs/informes-locales/ciclo-latido.json`: PID, hora, tarea actual) cada vez que cambia de paso y cada minuto.
- Al arrancar: si hay filas `en curso` y no hay un ciclo vivo con latido reciente, esas filas pasan a `parada` con nota y aviso `alerta`. **Nunca se reintentan solas:** su worktree y rama quedan para que Emilio decida. Las filas `lista para revision` se retoman en el paso de revision (el commit ya existe), una vez.
- Tras una suspension el reloj salta: los tiempos se miden con la hora real, y si el hueco entre latidos supera 10 minutos, la tarea en curso se da por fallida (no se asume nada del proceso hijo).
- No se programa nada nuevo en el Programador de tareas hasta que Emilio ejecute `activar-ciclo.ps1`.

## 8. Medicion del consumo

Un CSV local por tarea y dueno: `docs/informes-locales/consumo-ciclo.csv` (`hora,tarea,dueno,fase,entrada,salida,minutos`). Codex sale del `tokens used` del `.log` de la tarea; el revisor, de `tokens.csv` (ya lo escribe `revisar-rama.ps1`). El resumen de cada corrida suma por dueno y se manda a Discord. Es ignorado por git. No se contabiliza el cupo restante: ninguno de los dos clientes lo expone por linea de comandos de forma estable.

## 9. Lo que NO puede hacerse todavia (y por que)

| Pendiente | Motivo |
| --- | --- |
| Que Claude trabaje solo, sin sesion | Ver `bucle-claude.md` y la evaluacion de la Fase 4: sin `--restricted` no hay forma comprobada de limitar escritura a un worktree; con `--restricted` se pierden los candados de `.claude/`. |
| Reparto automatico por cupo restante | Ni Claude ni Codex dan el cupo restante de forma estable por CLI; solo se reacciona al limite. |
| Detectar el limite con seguridad | El texto real del mensaje de limite no se ha visto; se usa una expresion regular amplia que podria dar falsos positivos (por eso solo se mira cuando el fallo es del propio cliente). |
| Revisar a Claude con Codex sin sesion | Requiere probar `codex exec` en solo lectura con un diff; se hace con una sola prueba acotada. |
| Probar flujos con sesion en el emulador | La base de Supabase es produccion; las pruebas del emulador y de Playwright solo recorren pantallas publicas. |
| Cambiar la cola (agregar filas, mas campos) antes de las 06:00 del 2026-12-07 | La corrida de las 04:00 usa los scripts actuales; esos cambios esperan. |
| Unir solo tareas de `scripts/`, `.claude/`, `.codex/`, `.github/`, dependencias o capas delicadas | Decision: siguen siendo de Claude/Emilio con revisor Opus. |
| Cierre automatico en Notion | El espacio agoto los bloques gratuitos. |
| Que el emulador corra a la vez que Emilio usa el PC sin molestarlo | Hay unos 2 GB de RAM libres habitualmente; el script tiene un piso de RAM y un archivo de pausa, pero compite por CPU. |
