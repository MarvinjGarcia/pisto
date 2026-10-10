export const GRANULARITIES = ['day', 'week', 'month'] as const;
export type Granularity = (typeof GRANULARITIES)[number];

/** Upper bound of points per currency in one response (documented in docs/statistics-settings.md). */
export const MAX_POINTS = 400;

const DAY_MS = 86_400_000;

// All dates here are civil dates ("YYYY-MM-DD") handled as UTC so no timezone or
// daylight-saving shift can move a day; the profile timezone is applied in SQL.
const parse = (date: string) => new Date(`${date}T00:00:00Z`);
const format = (date: Date) => date.toISOString().slice(0, 10);

export function addDays(date: string, days: number): string {
  return format(new Date(parse(date).getTime() + days * DAY_MS));
}

/** Days between two civil dates, both included. */
export function inclusiveDays(from: string, to: string): number {
  return Math.round((parse(to).getTime() - parse(from).getTime()) / DAY_MS) + 1;
}

/** First day of the period (ISO week starting Monday, or calendar month) that holds `date`. */
export function periodStart(date: string, granularity: Granularity): string {
  if (granularity === 'day') return date;
  if (granularity === 'month') return `${date.slice(0, 7)}-01`;
  const weekday = parse(date).getUTCDay(); // 0 = Sunday
  return addDays(date, -((weekday + 6) % 7));
}

/** Last day of the period that starts on `start`. */
export function periodEnd(start: string, granularity: Granularity): string {
  if (granularity === 'day') return start;
  if (granularity === 'week') return addDays(start, 6);
  const next = parse(start);
  next.setUTCMonth(next.getUTCMonth() + 1);
  return addDays(format(next), -1);
}

function nextStart(start: string, granularity: Granularity): string {
  if (granularity === 'day') return addDays(start, 1);
  if (granularity === 'week') return addDays(start, 7);
  const next = parse(start);
  next.setUTCMonth(next.getUTCMonth() + 1);
  return format(next);
}

/** Every period start covering [from, to]; the first and last periods may be partial. */
export function periodStarts(
  from: string,
  to: string,
  granularity: Granularity,
): string[] {
  const last = periodStart(to, granularity);
  const result: string[] = [];
  for (
    let start = periodStart(from, granularity);
    start <= last;
    start = nextStart(start, granularity)
  ) {
    result.push(start);
    // The caller rejects oversized ranges first; this only stops a runaway loop.
    if (result.length > 10_000) break;
  }
  return result;
}

/** The range of identical length that ends the day before `from`. */
export function previousRange(
  from: string,
  to: string,
): { from: string; to: string } {
  const length = inclusiveDays(from, to);
  const previousTo = addDays(from, -1);
  return { from: addDays(previousTo, -(length - 1)), to: previousTo };
}
