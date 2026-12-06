# Cola de tareas

Copia este archivo a `docs/COLA.md` (local, ignorado por git) y agrega una fila por tarea.
Si existe el archivo `docs/PARAR`, ningún script del bucle toma tareas nuevas.

- `id`: minúsculas, números, punto y guion; único.
- `tarea`: ruta de la ficha dentro de `docs/tareas/`.
- `dueño`: `codex`, `claude` o `emilio`.
- `delicado`: `si` o `no`. El bucle solo toma las filas con `no`.
- `estado`: `pendiente`, `en curso`, `lista para revisión`, `en PR`, `hecha` o `parada`.
- `rama`: `feat|fix|chore|docs|test/nombre`.
- `notas`: texto corto, sin `|`, secretos ni datos de usuarios.

El bucle toma la primera fila `pendiente` de arriba hacia abajo.

| id | tarea | dueño | delicado | estado | rama | notas |
| --- | --- | --- | --- | --- | --- | --- |
