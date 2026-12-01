# Plan · Ganancias usa la regla de fecha de fin (resto del bloque 1.2)

- **Rama:** `fix/ganancias-fecha-fin`. Solo `artrider-mobile/` y documentos. Sin SQL, sin funciones, sin cambios de precios.
- **Contexto:** la regla D1 de `docs/PLAN_pagos-reembolsos.md` (finalizar desde el día de `end_date`, hora de Ecuador) está en el SQL y en el botón «Finalizar». Ganancias decide solo por estado.

## Regla
Una reserva cuenta como ganada («Por cobrar», «Ganaste») si está `COMPLETED` **y** `end_date <= hoy en Ecuador`. Una `COMPLETED` con fin futuro (solo posible en datos anteriores a la validación del servidor) se muestra como «Próximos ingresos» / «Ganarás». El resto de estados no cambia.

## Cambios
- `src/utils/earnings.ts`: `earningStatusOf` recibe la reserva y `now`; `isEarned` decide la etiqueta.
- `src/screens/provider/ProviderBookingDetailScreen.tsx`: usa las mismas funciones.
- `scripts/test-partner.ts`: bordes (hoy, mañana, 23:30 en Ecuador, varios días).

## Reversión
Revertir el commit; no hay datos ni servicios afectados.
