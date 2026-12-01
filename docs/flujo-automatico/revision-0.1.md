## Revisión Opus · chore/flujo-automatico · rondas 1 y 2

- Ronda 1: BLOQUEA (6 altos y 6 medios en candados y scripts). Corregidos o declarados como límites en `docs/DECISIONES.md`.
- Ronda 2: sin altos. 2 medios y 2 bajos (filtro sobre la reversión, volcado de variables de entorno, CASCADE demasiado estricto, `git checkout` sobre scripts). Los cuatro se corrigieron **después** de la ronda 2 y no se volvieron a revisar; pasan las pruebas de los candados (165) y la simulación del filtro SQL.
- Sin probar: `aplicar-sql.ps1` y `desplegar-funcion.ps1` contra un servidor real.
Verificación: OK

VEREDICTO: LIMPIO
