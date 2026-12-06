# Claude sin supervisión en el ciclo continuo: evaluación (Fase 4)

Fecha: 2026-12-06. Resultado: **no se construyó `bucle-claude.ps1`**. El carril de Claude queda manual, y el ciclo usa a Claude solo como revisor.

## Qué se evaluó
Lanzar una sesión `claude -p` sin nadie delante para que implemente una tarea y la deje en un PR, igual que hace Codex con `tarea-codex.ps1`.

## Por qué no
1. **Permisos.** Una sesión `-p` sin pantalla necesita las acciones aprobadas de antemano. Eso se decide en `.claude/settings*.json` y en los hooks, que solo cambia Emilio; abrir esa puerta desde un script sería rodear los candados.
2. **Los candados no se pueden dar por probados en ese modo.** Los hooks (guard y el filtro de seguridad) están pensados para sesiones interactivas; no hay prueba de que cubran igual a un `-p` que corre solo durante horas. Sin esa prueba, un error costaría más que lo que se gana.
3. **Lo que hace Claude es lo delicado.** Pagos, reembolsos, RLS, SQL, Edge Functions, llaves y auth son de Claude y de Emilio, con `planificador-critico` y el TOPE de `CLAUDE.md`. Justo eso no debe correr sin supervisión.
4. **El cupo.** El revisor Opus ya consume el cupo de Claude en cada tarea del ciclo; sumar implementación sin supervisión agotaría los límites (30 a 300 minutos de espera) y frenaría también las revisiones.

## Qué se hace en su lugar
- Claude revisa todo lo que escribe Codex (`revisar-rama.ps1`, solo lectura, sin herramientas).
- Claude implementa en sesiones con Emilio presente; el ciclo no toma filas con dueño `claude` ni las une.
- Si Emilio quiere más adelante un carril de Claude sin supervisión: debe definir primero qué permisos puede tener (`.claude/`), probar los hooks en modo `-p` con un caso inofensivo y registrarlo como decisión nueva.

## Prueba hecha
Ninguna llamada real a `claude -p` en esta fase: la evaluación no la necesita, porque el bloqueo es de permisos y de política, no técnico.
