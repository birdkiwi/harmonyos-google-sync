import { emptyData, FieldSet, Item, SyncData } from '../model/SyncData';
import { tr } from '../util/Strings';
import { compactDate, expandDate, localDate, localMidnight, parseStamp, utcStamp } from './TimeZones';

/** Calendar event fields on top of the generic record in SyncData.ets. */
export const E_TITLE: string = 'title';
export const E_LOCATION: string = 'location';
export const E_DESCRIPTION: string = 'description';
/** "D|start date|end date (exclusive)" or "T|start ms|end ms". */
export const E_TIME: string = 'time';
export const E_TIME_ZONE: string = 'timeZone';
/** Normalized RRULE without the "RRULE:" prefix; empty if not repeating. */
export const E_RRULE: string = 'rrule';
/** Minutes before the start, sorted, comma separated (Google's meaning). */
export const E_REMINDERS: string = 'reminders';
/** Guests and meeting link go from Google to the phone only. */
export const E_ATTENDEES: string = 'attendees';
export const E_MEETING: string = 'meeting';
/** Skipped occurrences: "YYYYMMDD" (all-day) or "YYYYMMDDTHHMMSSZ". */
export const E_EXDATES: string = 'exdates';
/** Google reference ("e:<id>" or "r:<id>"); stored on the phone event, never merged. */
export const E_REF: string = 'ref';

export const EVENT_FIELDS: FieldSet = {
  scalars: [E_TITLE, E_LOCATION, E_DESCRIPTION, E_TIME, E_TIME_ZONE, E_RRULE, E_REMINDERS, E_ATTENDEES, E_MEETING],
  lists: [E_EXDATES]
};

/** Fields this app may change on Google. */
export const GOOGLE_EDITABLE: string[] =
  [E_TITLE, E_LOCATION, E_DESCRIPTION, E_TIME, E_TIME_ZONE, E_RRULE, E_REMINDERS, E_EXDATES];

/** Prefix of events that are copied to the phone but never changed on Google. */
export const REF_EDITABLE: string = 'e:';
export const REF_READ_ONLY: string = 'r:';

export function emptyEvent(): SyncData {
  const data: SyncData = emptyData(EVENT_FIELDS);
  data.scalars[E_REF] = '';
  return data;
}

export interface EventTime {
  allDay: boolean;
  /** All-day: "YYYY-MM-DD"; the end day is exclusive. */
  startDate: string;
  endDate: string;
  startMs: number;
  endMs: number;
}

export function encodeTime(t: EventTime): string {
  return t.allDay ? `D|${t.startDate}|${t.endDate}` : `T|${t.startMs}|${t.endMs}`;
}

export function decodeTime(encoded: string): EventTime {
  const p: string[] = encoded.split('|');
  if (p[0] === 'D') {
    return {
      allDay: true,
      startDate: p[1],
      endDate: p[2],
      startMs: localMidnight(p[1]),
      endMs: localMidnight(p[2])
    };
  }
  return { allDay: false, startDate: '', endDate: '', startMs: Number(p[1]), endMs: Number(p[2]) };
}

export function eventTitle(data: SyncData): string {
  return data.scalars[E_TITLE] || tr('no_title');
}

export function eventKeys(data: SyncData): string[] {
  const ref: string = data.scalars[E_REF] ?? '';
  return ref === '' ? [] : [ref];
}

export function sameEvent(a: SyncData, b: SyncData): boolean {
  return (a.scalars[E_REF] ?? '') !== '' && a.scalars[E_REF] === b.scalars[E_REF];
}

export function noEvent(_data: SyncData): boolean {
  return false;
}

// ---- Repeat rules ----

const RULE_ORDER: string[] = ['FREQ', 'INTERVAL', 'COUNT', 'UNTIL', 'BYDAY', 'BYMONTHDAY', 'BYMONTH'];
const WEEKDAYS: string[] = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];
const FREQUENCIES: string[] = ['YEARLY', 'MONTHLY', 'WEEKLY', 'DAILY'];

export interface Recurrence {
  /** Normalized rule, or '' when the event does not repeat. */
  rrule: string;
  exdates: string[];
  /** False when the phone cannot represent the rule. */
  supported: boolean;
}

function parseRule(rule: string): Map<string, string> {
  const parts: Map<string, string> = new Map();
  rule.split(';').forEach((p: string) => {
    const at: number = p.indexOf('=');
    if (at > 0) {
      parts.set(p.substring(0, at).toUpperCase(), p.substring(at + 1).toUpperCase());
    }
  });
  return parts;
}

function sortNumbers(list: string): string {
  return list.split(',').map((s: string) => Number(s)).sort((a: number, b: number) => a - b).join(',');
}

/** Ordinal weekdays ("2MO") are only representable monthly, weeks 1-4. */
function byDaySupported(value: string, freq: string): boolean {
  return value.split(',').every((d: string) => {
    const m: RegExpMatchArray | null = d.match(/^([+-]?\d+)?(MO|TU|WE|TH|FR|SA|SU)$/);
    if (!m) {
      return false;
    }
    if (!m[1]) {
      return freq === 'WEEKLY';
    }
    const n: number = Number(m[1]);
    return freq === 'MONTHLY' && n >= 1 && n <= 4;
  });
}

function sortByDay(value: string): string {
  const key = (d: string): number => {
    const day: number = WEEKDAYS.indexOf(d.substring(d.length - 2));
    const n: number = d.length > 2 ? Number(d.substring(0, d.length - 2)) : 0;
    return n * 10 + day;
  };
  return value.split(',').sort((a: string, b: string) => key(a) - key(b)).join(',');
}

/** Rewrites a rule in one canonical form, so equal rules compare equal. */
export function normalizeRule(rule: string, timeZone: string, allDay: boolean): Recurrence {
  const parts: Map<string, string> = parseRule(rule);
  const freq: string = parts.get('FREQ') ?? '';
  let supported: boolean = FREQUENCIES.includes(freq);
  const out: string[] = [];
  parts.forEach((value: string, key: string) => {
    if (key === 'WKST') {
      return;
    }
    if (!RULE_ORDER.includes(key)) {
      supported = false;
    } else if (key === 'BYDAY' && !byDaySupported(value, freq)) {
      supported = false;
    } else if (key === 'BYMONTHDAY' && (!/^\d+(,\d+)*$/.test(value) || freq === 'WEEKLY' || freq === 'DAILY')) {
      supported = false;
    } else if (key === 'BYMONTH' && (!/^\d+(,\d+)*$/.test(value) || freq !== 'YEARLY')) {
      supported = false;
    }
  });
  RULE_ORDER.forEach((key: string) => {
    let value: string | undefined = parts.get(key);
    if (value === undefined || (key === 'INTERVAL' && value === '1') || (key === 'COUNT' && value === '0')) {
      return;
    }
    if (key === 'UNTIL') {
      const ms: number = parseStamp(value, timeZone);
      value = isNaN(ms) ? value : (allDay ? value.substring(0, 8) : utcStamp(ms));
    } else if (key === 'BYDAY') {
      value = sortByDay(value);
    } else if (key === 'BYMONTHDAY' || key === 'BYMONTH') {
      value = sortNumbers(value);
    }
    out.push(`${key}=${value}`);
  });
  return { rrule: out.join(';'), exdates: [], supported: supported };
}

/** Normalizes an exception date to "YYYYMMDD" or a UTC stamp. */
export function normalizeExdate(value: string, timeZone: string, allDay: boolean): string {
  if (allDay) {
    return value.substring(0, 8);
  }
  const ms: number = parseStamp(value, timeZone);
  return isNaN(ms) ? value : utcStamp(ms);
}

/** Google's recurrence lines ("RRULE:...", "EXDATE;TZID=...:...") to canonical form. */
export function fromRecurrenceLines(lines: string[], timeZone: string, allDay: boolean): Recurrence {
  const rules: string[] = lines.filter((l: string) => l.toUpperCase().startsWith('RRULE:'));
  const result: Recurrence = rules.length === 1 ? normalizeRule(rules[0].substring(6), timeZone, allDay) :
    { rrule: '', exdates: [], supported: rules.length === 0 };
  lines.forEach((line: string) => {
    const upper: string = line.toUpperCase();
    if (upper.startsWith('RDATE') || upper.startsWith('EXRULE')) {
      result.supported = false;
    }
    if (!upper.startsWith('EXDATE')) {
      return;
    }
    const colon: number = line.indexOf(':');
    const params: string = line.substring(0, colon);
    const tzMatch: RegExpMatchArray | null = params.match(/TZID=([^;:]+)/i);
    const zone: string = tzMatch ? tzMatch[1] : timeZone;
    line.substring(colon + 1).split(',').forEach((v: string) => {
      if (v.trim() !== '') {
        result.exdates.push(normalizeExdate(v.trim(), zone, allDay));
      }
    });
  });
  return result;
}

/** Canonical rule and exception dates back to Google's recurrence lines. */
export function toRecurrenceLines(rrule: string, exdates: string[], allDay: boolean): string[] {
  if (rrule === '') {
    return [];
  }
  const lines: string[] = [`RRULE:${rrule}`];
  if (exdates.length > 0) {
    lines.push((allDay ? 'EXDATE;VALUE=DATE:' : 'EXDATE:') + exdates.slice().sort().join(','));
  }
  return lines;
}

/** Instant of an exception date, for comparing it with the sync window. */
export function exdateMs(value: string): number {
  return value.length === 8 ? localMidnight(expandDate(value)) : parseStamp(value, '');
}

export function exdateItems(values: string[], windowStart: number): Item[] {
  return Array.from(new Set(values)).filter((v: string) => exdateMs(v) >= windowStart).sort()
    .map((v: string): Item => {
      return { value: v, label: '' };
    });
}

// ---- The phone's recurrence rule ----

/** Same shape as calendarManager.RecurrenceRule, kept here so this file has no system imports. */
export interface PhoneRule {
  recurrenceFrequency: number;
  expire?: number;
  count?: number;
  interval?: number;
  excludedDates?: number[];
  daysOfWeek?: number[];
  daysOfMonth?: number[];
  weeksOfMonth?: number[];
  monthsOfYear?: number[];
  daysOfYear?: number[];
  weeksOfYear?: number[];
}

/** Canonical rule to the phone's format. Exception dates are added by the caller. */
export function toPhoneRule(rrule: string, allDay: boolean): PhoneRule | undefined {
  if (rrule === '') {
    return undefined;
  }
  const parts: Map<string, string> = parseRule(rrule);
  const rule: PhoneRule = { recurrenceFrequency: FREQUENCIES.indexOf(parts.get('FREQ') ?? 'DAILY') };
  const numbers = (key: string): number[] | undefined =>
    parts.has(key) ? (parts.get(key) as string).split(',').map((s: string) => Number(s)) : undefined;
  if (parts.has('INTERVAL')) {
    rule.interval = Number(parts.get('INTERVAL'));
  }
  if (parts.has('COUNT')) {
    rule.count = Number(parts.get('COUNT'));
  }
  if (parts.has('UNTIL')) {
    const until: string = parts.get('UNTIL') as string;
    // An all-day series ends on that day, so the whole day counts.
    rule.expire = allDay ? localMidnight(expandDate(until)) + 24 * 3600 * 1000 - 1 : parseStamp(until, '');
  }
  if (parts.has('BYDAY')) {
    const days: string[] = (parts.get('BYDAY') as string).split(',');
    rule.daysOfWeek = days.map((d: string) => WEEKDAYS.indexOf(d.substring(d.length - 2)) + 1);
    if (days.some((d: string) => d.length > 2)) {
      rule.weeksOfMonth = days.map((d: string) => Number(d.substring(0, d.length - 2)));
    }
  }
  rule.daysOfMonth = numbers('BYMONTHDAY');
  rule.monthsOfYear = numbers('BYMONTH');
  return rule;
}

/** The phone's rule to canonical form. Parts that RRULE cannot express are dropped. */
export function fromPhoneRule(rule: PhoneRule | undefined, allDay: boolean): string {
  if (!rule || rule.recurrenceFrequency < 0 || rule.recurrenceFrequency >= FREQUENCIES.length) {
    return '';
  }
  const parts: string[] = [`FREQ=${FREQUENCIES[rule.recurrenceFrequency]}`];
  if (rule.interval && rule.interval > 1) {
    parts.push(`INTERVAL=${Math.floor(rule.interval)}`);
  }
  if (rule.count && rule.count > 0) {
    parts.push(`COUNT=${Math.floor(rule.count)}`);
  }
  if (rule.expire && rule.expire > 0) {
    parts.push(`UNTIL=${allDay ? compactDate(localDate(rule.expire)) :
      utcStamp(rule.expire)}`);
  }
  const days: number[] = (rule.daysOfWeek ?? []).filter((d: number) => d >= 1 && d <= 7);
  if (days.length > 0) {
    const weeks: number[] = rule.weeksOfMonth ?? [];
    const byDay: string[] = days.map((d: number, i: number) =>
      (i < weeks.length && weeks[i] >= 1 && weeks[i] <= 4 ? weeks[i].toString() : '') + WEEKDAYS[d - 1]);
    parts.push(`BYDAY=${sortByDay(byDay.join(','))}`);
  }
  if (rule.daysOfMonth && rule.daysOfMonth.length > 0) {
    parts.push(`BYMONTHDAY=${sortNumbers(rule.daysOfMonth.join(','))}`);
  }
  if (rule.monthsOfYear && rule.monthsOfYear.length > 0) {
    parts.push(`BYMONTH=${sortNumbers(rule.monthsOfYear.join(','))}`);
  }
  return parts.join(';');
}

/** When the event's last occurrence ends; Infinity for open-ended series. */
export function lastEnd(data: SyncData): number {
  const time: string = data.scalars[E_TIME];
  if (time === '') {
    return Infinity;
  }
  const t: EventTime = decodeTime(time);
  const rrule: string = data.scalars[E_RRULE];
  if (rrule === '') {
    return t.endMs;
  }
  const until: string | undefined = parseRule(rrule).get('UNTIL');
  return until ? parseStamp(until, '') + (t.endMs - t.startMs) + 24 * 3600 * 1000 : Infinity;
}

export function sortedMinutes(values: number[]): string {
  return Array.from(new Set(values.filter((v: number) => !isNaN(v)).map((v: number) => Math.round(v))))
    .sort((a: number, b: number) => a - b).join(',');
}

export function minutesList(encoded: string): number[] {
  return encoded === '' ? [] : encoded.split(',').map((s: string) => Number(s));
}
