// Pruebas de fechas, disponibilidad, total por días y estados de reserva. Ejecutar: pnpm test:calendar
import assert from 'node:assert/strict';

import { isUncertainHttpStatus, LIVE_REFUND_STATUSES } from '../../supabase/functions/_shared/refunds.ts';
import { addDaysKey, daysInclusive, formatRangeLabel, monthGrid, todayKey } from '../src/utils/calendar.ts';
import { computeCartTotals, DEFAULT_PRICING_RATES, riderDailyPrice, riderLineTotal } from '../src/utils/pricing.ts';
import { bookingsByDay, ecuadorTodayKey, rentalDays, segmentOf, upcomingCountByListing } from '../src/utils/providerBookings.ts';

let checks = 0;
function eq<T>(actual: T, expected: T, label: string) {
  assert.deepEqual(actual, expected, label);
  checks += 1;
}

type Booking = Parameters<typeof segmentOf>[0];
function booking(status: string, start: string, end: string, listing = 'l1'): Booking {
  return { id: `${status}-${start}`, status, start_date: start, end_date: end, listing_id: listing } as unknown as Booking;
}

// Fechas: aritmética sin zona horaria
eq(addDaysKey('2026-12-31', 1), '2027-01-01', 'cambio de año');
eq(addDaysKey('2028-02-28', 1), '2028-02-29', 'año bisiesto');
eq(addDaysKey('2027-03-01', -1), '2027-02-28', 'resta de un día');
eq(todayKey(new Date(2026, 10, 6)), '2026-11-06', 'clave local con ceros');
eq(monthGrid(2026, 11).flat().filter((d) => d !== null).length, 31, 'diciembre tiene 31 celdas');
eq(monthGrid(2026, 11)[0].indexOf(1), 1, '1 dic 2026 es martes (lunes primero)');

// Días cobrables: inclusivos, y la app y el Partner usan el mismo criterio
for (const [from, to, days] of [['2026-11-17', '2026-11-17', 1], ['2026-11-17', '2026-11-19', 3], ['2026-12-30', '2027-01-02', 4]] as const) {
  eq(daysInclusive(from, to), days, `daysInclusive ${from} ${to}`);
  eq(rentalDays(from, to), days, `rentalDays ${from} ${to}`);
}
eq(formatRangeLabel('2026-11-17', '2026-11-17'), '17 nov · 1 día', 'etiqueta de un día');

// Total de una reserva: precio diario del Rider × días × cantidad, redondeo .99 solo al total
const daily = riderDailyPrice(8000, DEFAULT_PRICING_RATES);
const subtotal = riderLineTotal(daily, daysInclusive('2026-11-17', '2026-11-19'), 2);
eq(subtotal, 55200, '92.00 × 3 días × 2');
eq(computeCartTotals(subtotal, DEFAULT_PRICING_RATES), { subtotal: 55200, serviceFee: 2799, total: 57999 }, 'total de la reserva');

// «Hoy» en Ecuador (UTC−5)
eq(ecuadorTodayKey(new Date('2026-12-01T04:59:00Z')), '2026-11-30', 'antes de medianoche en Ecuador');
eq(ecuadorTodayKey(new Date('2026-12-01T05:00:00Z')), '2026-12-01', 'medianoche en Ecuador');

// Estados de reserva → segmento
const now = new Date('2026-12-10T17:00:00Z');
eq(segmentOf(booking('AWAITING_SIGNATURES', '2026-12-20', '2026-12-21'), now), 'pending', 'sin responder');
for (const status of ['PAID', 'ACTIVE']) {
  eq(segmentOf(booking(status, '2026-12-11', '2026-12-12'), now), 'upcoming', `${status} futura`);
  eq(segmentOf(booking(status, '2026-12-10', '2026-12-12'), now), 'inProgress', `${status} empieza hoy`);
  eq(segmentOf(booking(status, '2026-12-01', '2026-12-02'), now), 'inProgress', `${status} vencida sin finalizar`);
}
for (const status of ['COMPLETED', 'CANCELLED', 'DISPUTE', 'ARCHIVED']) {
  eq(segmentOf(booking(status, '2026-12-20', '2026-12-21'), now), 'history', status);
}

// Disponibilidad: qué días quedan ocupados
const occupied = bookingsByDay([
  booking('ACTIVE', '2026-12-30', '2027-01-01'),
  booking('CANCELLED', '2026-12-30', '2026-12-31'),
  booking('ARCHIVED', '2026-12-30', '2026-12-31'),
]);
eq([...occupied.keys()], ['2026-12-30', '2026-12-31', '2027-01-01'], 'rango inclusivo, cruza de año');
eq(occupied.get('2026-12-30')?.length, 1, 'canceladas y archivadas no ocupan');
eq(upcomingCountByListing([
  booking('PAID', '2026-12-09', '2026-12-10'),
  booking('PAID', '2026-12-01', '2026-12-09'),
  booking('COMPLETED', '2026-12-20', '2026-12-21'),
], now), { l1: 1 }, 'solo vigentes no terminadas');

// Reembolsos: solo un 4xx explícito (salvo 408) es un rechazo; lo demás es incierto
eq([400, 401, 422].map(isUncertainHttpStatus), [false, false, false], 'rechazo explícito');
eq([408, 500, 502, 504, 302].map(isUncertainHttpStatus), [true, true, true, true, true], 'incierto');
eq([...LIVE_REFUND_STATUSES], ['PENDING', 'SUCCEEDED', 'UNKNOWN', 'MANUAL_REQUIRED'], 'estados vivos');

console.log(`OK: ${checks} comprobaciones de fechas, disponibilidad y estados`);
