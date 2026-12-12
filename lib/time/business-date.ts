import { addDays, partsInZone, zonedDateTimeToUtc } from "./zoned";

const pad = (n: number) => String(n).padStart(2, "0");

function minutesOf(time: string): number {
  const [h, m] = time.split(":").map(Number);
  return h * 60 + (m || 0);
}

/** Operational (business) date of an instant: the day starts at `dayStart` (e.g. "08:00"). */
export function businessDateOf(now: Date, timeZone: string, dayStart: string): string {
  const p = partsInZone(now, timeZone);
  const local = `${p.year}-${pad(p.month)}-${pad(p.day)}`;
  return p.hour * 60 + p.minute < minutesOf(dayStart) ? addDays(local, -1) : local;
}

/**
 * Due instant for a time of day on a business date. Times before the day start belong to the
 * next calendar day (a 02:00 deadline of business date D happens on D+1).
 */
export function dueAtFor(businessDate: string, time: string, timeZone: string, dayStart: string): Date {
  const calendarDate = minutesOf(time) < minutesOf(dayStart) ? addDays(businessDate, 1) : businessDate;
  return zonedDateTimeToUtc(calendarDate, time, timeZone);
}
