import "server-only";
import { createSupabaseAdminClient } from "@/lib/supabaseAdmin";

function relationOne<T>(value:T | T[] | null) { return Array.isArray(value) ? value[0] : value; }
export async function stockByDate(listingIds:string[], startDate:string, endDate:string) {
  const counts = new Map<string,number>();
  if (!listingIds.length) return counts;
  const admin = createSupabaseAdminClient();
  const { data: units, error: unitsError, count: unitCount } = await admin
    .from("equipment_units")
    .select("id, listing_id",{count:"exact"})
    .in("listing_id", listingIds)
    .eq("internal_status", "AVAILABLE");
  if (unitsError || (unitCount != null && unitCount !== units?.length)) throw new Error("No se pudo validar el inventario.");

  const unitIds = (units ?? []).map((unit) => unit.id);
  const [bookingUnitsResult, calendarResult] = unitIds.length
    ? await Promise.all([
        admin
          .from("booking_units")
          .select("equipment_unit_id, booking:bookings!inner(start_date, end_date, status)",{count:"exact"})
          .lte("booking.start_date", endDate)
          .gte("booking.end_date", startDate)
          .in("equipment_unit_id", unitIds),
        admin
          .from("availability_calendar")
          .select("equipment_unit_id, start_date, end_date",{count:"exact"})
          .in("equipment_unit_id", unitIds)
          .lte("start_date", endDate)
          .gte("end_date", startDate),
      ])
    : [{ data: [], error: null, count: 0 }, { data: [], error: null, count: 0 }];
  if ([bookingUnitsResult,calendarResult].some(r=>r.error || (r.count!=null && r.count!==r.data?.length))) throw new Error("No se pudo comprobar la disponibilidad.");

  const blockedUnitIds = new Set<string>();
  for (const row of bookingUnitsResult.data ?? []) {
    const booking = relationOne(row.booking as { start_date: string; end_date: string; status: string } | { start_date: string; end_date: string; status: string }[]);
    if (
      booking &&
      !["CANCELLED", "ARCHIVED"].includes(booking.status) &&
      booking.start_date.slice(0,10) <= endDate &&
      booking.end_date.slice(0,10) >= startDate
    ) blockedUnitIds.add(row.equipment_unit_id);
  }
  for (const row of calendarResult.data ?? []) blockedUnitIds.add(row.equipment_unit_id);

  for (const unit of units ?? []) if (!blockedUnitIds.has(unit.id)) counts.set(unit.listing_id,(counts.get(unit.listing_id) ?? 0)+1);
  return counts;
}
