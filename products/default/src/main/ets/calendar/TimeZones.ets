/** Converts between UTC instants and wall-clock time in a named time zone. */
export type OffsetProvider = (timeZone: string, utcMs: number) => number;

let provider: OffsetProvider = (_timeZone: string, utcMs: number): number =>
  -new Date(utcMs).getTimezoneOffset() * 60000;

/** The app installs the system time zone database here at startup. */
export function setOffsetProvider(p: OffsetProvider): void {
  provider = p;
}

export function offsetMs(timeZone: string, utcMs: number): number {
  return provider(timeZone, utcMs);
}

/** UTC instant of a wall-clock time in `timeZone`. */
export function zonedToUtc(y: number, mo: number, d: number, h: number, mi: number, s: number,
  timeZone: string): number {
  const guess: number = Date.UTC(y, mo - 1, d, h, mi, s);
  const first: number = offsetMs(timeZone, guess);
  const second: number = offsetMs(timeZone, guess - first);
  return guess - second;
}

function pad(n: number, width: number = 2): string {
  return n.toString().padStart(width, '0');
}

/** "YYYY-MM-DD" in the phone's own time zone. */
export function localDate(ms: number): string {
  const d: Date = new Date(ms);
  return `${pad(d.getFullYear(), 4)}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
}

/** Midnight at the start of a "YYYY-MM-DD" day in the phone's own time zone. */
export function localMidnight(date: string): number {
  const p: string[] = date.split('-');
  return new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2])).getTime();
}

/**
 * The day a phone all-day timestamp belongs to. Stored midnights may be in
 * local time or UTC; the nearest noon is the same day for both.
 */
export function nearestLocalDate(ms: number): string {
  return localDate(ms + 12 * 3600 * 1000);
}

export function addDays(date: string, days: number): string {
  const p: string[] = date.split('-');
  const d: Date = new Date(Date.UTC(Number(p[0]), Number(p[1]) - 1, Number(p[2]) + days));
  return `${pad(d.getUTCFullYear(), 4)}-${pad(d.getUTCMonth() + 1)}-${pad(d.getUTCDate())}`;
}

/** iCalendar UTC stamp, "YYYYMMDDTHHMMSSZ". */
export function utcStamp(ms: number): string {
  const d: Date = new Date(ms);
  return `${pad(d.getUTCFullYear(), 4)}${pad(d.getUTCMonth() + 1)}${pad(d.getUTCDate())}T` +
    `${pad(d.getUTCHours())}${pad(d.getUTCMinutes())}${pad(d.getUTCSeconds())}Z`;
}

/** "YYYY-MM-DD" to iCalendar "YYYYMMDD" and back. */
export function compactDate(date: string): string {
  return date.replace(/-/g, '');
}

export function expandDate(compact: string): string {
  return `${compact.substring(0, 4)}-${compact.substring(4, 6)}-${compact.substring(6, 8)}`;
}

/**
 * Parses an iCalendar date or date-time: "YYYYMMDD", "...THHMMSSZ" (UTC) or
 * "...THHMMSS" (wall-clock time in `timeZone`). NaN if malformed.
 */
export function parseStamp(value: string, timeZone: string): number {
  const m: RegExpMatchArray | null = value.match(/^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z?))?$/);
  if (!m) {
    return NaN;
  }
  const n = (i: number): number => m[i] ? Number(m[i]) : 0;
  if (!m[4]) {
    return localMidnight(`${m[1]}-${m[2]}-${m[3]}`);
  }
  if (m[7] === 'Z' || timeZone === '') {
    return m[7] === 'Z' ? Date.UTC(n(1), n(2) - 1, n(3), n(4), n(5), n(6)) :
      new Date(n(1), n(2) - 1, n(3), n(4), n(5), n(6)).getTime();
  }
  return zonedToUtc(n(1), n(2), n(3), n(4), n(5), n(6), timeZone);
}
