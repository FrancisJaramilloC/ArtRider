# Propuesta: bucle de Claude (nivel 3)

Fecha: 2026-12-06. Estado: **no implementado**. Lo que sí quedó construido es la coordinación entre bucles (ver el final).

Esta propuesta responde al encargo del bloque 4: crear `scripts/bucle-claude.ps1` solo si los permisos de `claude` en modo no interactivo se pueden acotar de forma segura; si no, dejar por escrito por qué.

## Qué se pudo acotar y qué no

Según `claude --help`:

- `--restricted` quita las herramientas que ejecutan comandos o código, ignora los archivos de configuración de usuario, proyecto y local (por tanto **no cargaría los ganchos ni las listas de bloqueo de `.claude/`**, que hoy hacen cumplir el TOPE; ver el motivo 5), confina las herramientas de archivo a los directorios de trabajo y rechaza `bypassPermissions`.
- `--tools "Read,Edit,Write,Grep,Glob"` limita las herramientas a una lista exacta, y `--permission-mode` fija cómo se responden los permisos.
- `--bare` solo acepta `ANTHROPIC_API_KEY` y nunca lee el inicio de sesión guardado, así que no sirve con la sesión de Emilio.

Con eso se podría armar una sesión que solo lea y escriba archivos dentro de un worktree, sin Bash. En papel es una frontera más estricta que la de Codex (decisión 15), pero la parte de escritura es hoy solo lo que dice la ayuda.

## Por qué no se implementa ahora

1. **Sin comprobar con herramientas de archivo.** `revisar-rama.ps1` ya usa `claude -p --restricted --tools ""` (sin ninguna herramienta) y hay registros de uso en el `tokens.csv` local, lo que indica que arranca con el inicio de sesión guardado. Lo que nadie ha probado es una sesión con `Read`/`Edit`/`Write` activas: no se sabe si el confinamiento al worktree y `acceptEdits` en modo `-p` se comportan como dice el texto de la ayuda. Probarlo gasta cupo de Claude y debe hacerse con Emilio presente.
2. **Sin Bash, nadie verifica.** La sesión no podría correr `verificar.ps1`. El control de alcance (carpetas permitidas, archivos nuevos, límite de diff, que la verificación no cambie el worktree) vive dentro de `tarea-codex.ps1`. Habría que extraerlo a una librería compartida sin romper el lanzador de Codex, que ya está probado.
3. **Conflicto con la decisión 17.** Lo que escribe Claude lo revisa el `revisor` de Codex. No existe un script que lo ejecute sin sesión interactiva. `revisar-rama.ps1 -Autor claude` usaría a Claude para revisar a Claude. Un bucle de Claude no debería llegar a PR sin esa revisión cruzada.
4. **Cupo compartido.** Un bucle de Claude gasta el mismo cupo del plan Pro que la sesión interactiva de Emilio.
5. **Sin candados de `.claude/`.** Como `--restricted` ignora la configuración del proyecto, los ganchos y las listas de bloqueo que hoy impiden saltarse el TOPE no se aplicarían. Toda la seguridad quedaría en la lista de herramientas y en las comprobaciones posteriores del script. Es un riesgo, no una ventaja, y obliga a que el control de alcance y la revisión cruzada sean más estrictos que en el flujo interactivo.

## Qué hace falta para activarlo (en este orden)

1. Una prueba supervisada y corta de `claude -p --restricted --tools "Read,Edit,Write,Grep,Glob"` sobre un worktree de prueba: comprobar que escribe dentro del worktree, que no puede escribir fuera del worktree ni en `.claude/`, `.git` ni archivos de configuración, y cuánto cupo gasta.
2. Extraer a `scripts/lib/` el control de alcance de `tarea-codex.ps1` (sin cambiar su comportamiento) y reutilizarlo.
3. Un script de revisión con Codex sin sesión interactiva (`codex exec` con el agente `revisor`), con las mismas reglas que `revisar-rama.ps1`: ficha y diff revisados en busca de secretos, informe sin respuesta cruda del modelo.
4. Entonces `scripts/bucle-claude.ps1`, con el mismo motor de `scripts/lib/bucle-funciones.ps1` (pasos inyectables), dueño `claude`, una sola instancia, `docs/PARAR`, máximo 3 tareas, parada por límite de uso o por 2 fallos, `-Simular`, `-Unir` apagado y llegada solo hasta PR abierto.

## Lo que ya quedó construido

- La cola ya separa por dueño: cada bucle solo toma filas de su dueño, y cada uno tendrá su propio candado de instancia (`bucle-codex`, y `bucle-claude` cuando exista).
- `Invoke-TomarTarea -RaizFichas <repo>` (y `scripts\cola.ps1 -Accion tomar -RaizFichas <repo>`) no toma una tarea si choca con una activa de **cualquier** dueño. Choca si tiene la misma rama, si el `Alcance:` o los `Archivos nuevos permitidos:` de las fichas se solapan (igual, uno contiene al otro, sin distinguir mayúsculas), o si alguna ficha no tiene un alcance legible. Cuentan como activas las filas `en curso`, `lista para revisión` y `en PR`.
- Solo se admiten alcances que sean rutas relativas simples (letras, números y `._@+()[]-`, separadas por `/`). Una ficha con comillas, comodines, `;`, rutas absolutas o `..` cuenta como conflicto, porque no se puede comparar.
- El alcance se compara al tomar la tarea. Editar la ficha de una tarea activa invalida la coordinación: las fichas de tareas en curso no se editan.
- La comprobación y la toma ocurren dentro del mismo candado de la cola, así que dos bucles que arranquen a la vez no pueden tomar tareas que tocan los mismos archivos. `scripts/pruebas/probar-coordinacion.ps1` lo prueba, incluida una carrera de dos procesos.
- `bucle-codex.ps1` ya usa esa comprobación.
