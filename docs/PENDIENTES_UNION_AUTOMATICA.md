# Union automatica del ciclo continuo: hallazgos pendientes (rama feat/ciclo-union-automatica)

Esta rama anade la union automatica encima del ciclo sin union (PR 61, ya unido). NO se une ni se activa hasta que Emilio y quien la revise
cierren los puntos de abajo. Con `-Unir` apagado (por defecto) el ciclo no une nada.

## Reglas ya implementadas (con pruebas en scripts/pruebas/probar-ciclo.ps1)
- Solo tareas con dueno codex; el revisor del informe debe existir y ser distinto del dueno.
- El PR debe ser del mismo repositorio, con base develop y la cabeza igual al SHA evaluado; el informe LIMPIO debe llevar ese mismo SHA.
- Justo antes de unir se vuelve a leer el PR; unir-pr.ps1 exige ademas HEAD igual a la cabeza y une con `--match-head-commit`.
- Delicado debe decir "no" en la cola Y en la ficha; si falta uno, no se une.
- Los archivos del PR deben estar dentro del Alcance de la ficha y fuera de la lista de archivos que nunca se unen solos
  (scripts, .claude, .codex, .github, supabase, art-rider, docs de plan/fichas/cola/decisiones, dependencias, configuracion de
  compilacion y de verificacion, .husky, patches, .env, .sql, capas delicadas).
- Sin lista de capas delicadas no se une y el ciclo no arranca.
- verificar.ps1 corre sobre la union de prueba rama + develop, solo si el worktree esta limpio; la union de prueba siempre se deshace.
- Topes por dia y por corrida, develop sano, reversion, 3 fallos seguidos (tambien por uniones fallidas).

## Hallazgos abiertos de la ultima revision Opus (commit 90ead04, BLOQUEA)
1. alta, scripts/ciclo/ciclo-funciones.ps1:87-90: `artrider-mobile/src/config.environment.ts` queda como unible y la prueba lo fija asi.
   La propuesta (seccion 3) dice que la configuracion nunca se une sola. Arreglo: tratar como no unibles `src/config*` y la configuracion
   de raiz no listada (por ejemplo `.mcp.json`) e invertir la prueba.
2. media, scripts/ciclo/ciclo-bucle.ps1:58-67: si la union tiene exito pero falla `Actualizar` a `hecha` (candado de la cola ocupado), el
   catch devuelve `fallo` y deja la fila en "en PR"; se omiten la comprobacion de develop y la de reversion tras una union real.
   Arreglo: si `Unido` es verdadero, verificar develop y buscar reversiones siempre, o anular `Run.Sano` antes de seguir.
3. media, scripts/ciclo/ciclo-bucle.ps1:42 y Step-Unir: la evaluacion (incluido verificar sobre rama + develop) se hace fuera del
   cerrojo `Global\ArtRider-union`; si otro carril une entre la evaluacion y la union, el verde ya no corresponde al develop real.
   Arreglo: evaluar dentro del cerrojo, o guardar el SHA de origin/develop evaluado y no unir si cambio.
4. baja, ciclo-pasos.ps1 (verificar y Step-DevelopSano): verificar.ps1 ejecuta codigo escrito por Codex con el entorno completo del
   ciclo. Arreglo: lanzar esos hijos con el mismo entorno limpio que usa tarea-codex.ps1.
5. baja, ciclo-bucle.ps1 (latido): falta el latido cada minuto y dar la tarea por fallida si el hueco pasa de 10 min (seccion 7).
6. baja, Test-InformeLimpioDelCommit / Get-RevisorInforme: dependen de que revisar-rama.ps1 escriba `Commit:` y `Revisor:`; si faltan,
   no se une (falla cerrado). Conviene exigir el revisor Opus que pide la decision 17.
7. baja, probar-ciclo.ps1: confirmar que verificar.ps1 la ejecuta.

## Hallazgos de la pasada anterior (commit 567a0bc) ya corregidos en esta rama
Revisor y dueno distintos, solo dueno codex, worktree limpio antes de verificar, notas genericas en la cola ("union fallida, ver informe
local"), delicado en cola y ficha, y pruebas de Step-EvaluarUnion / Step-Unir con git, gh y los hijos simulados.

## Historial de rondas (Opus)
- Pasada 1 (9ebc54e): PR e informe sin ligar al commit; renombres; -SinBandera.
- Pasada 2 (483b272): docs/PLAN.md y docs/tareas se unian solos; regex del informe rota; dependencias incompletas.
- Pasada 3 (c925ca6): base develop y SHA; capas vacias; configuracion de eslint/jest; alcance de la ficha.
- Ronda extra 1 (567a0bc): seis hallazgos (revisor igual al dueno, worktree sucio, notas, delicado, pruebas, sin ficha).
- Ronda extra 2 (90ead04, con contexto completo): los siete de arriba. Con eso se dividio el trabajo: parte A unida, esta rama pendiente.

## Antes de activar la union
1. Cerrar los puntos 1 a 3 y pasar una ronda del revisor Opus con el diseno, las decisiones y unir-pr.ps1 como contexto.
2. Emilio decide si quiere la union automatica y con que topes; se enciende con `-Unir`, nunca por defecto.
