import { GAttendee, GEntryPoint, GEvent, GEventTime, GReminder } from '../google/CalendarTypes';
import { clean, Item, SyncData } from '../model/SyncData';
import {
  decodeTime, E_ATTENDEES, E_DESCRIPTION, E_EXDATES, E_LOCATION, E_MEETING, E_REF, E_REMINDERS, E_RRULE, E_TIME,
  E_TIME_ZONE, E_TITLE, emptyEvent, encodeTime, EventTime, exdateItems, exdateMs, fromRecurrenceLines, minutesList,
  Recurrence, sortedMinutes, toRecurrenceLines
} from './EventData';
import { addDays, utcStamp } from './TimeZones';

/** Calendar-wide facts needed to read and write its events. */
export interface CalendarContext {
  timeZone: string;
  defaultReminders: number[];
  /** Only exception dates after this are synced; older ones are left alone. */
  windowStart: number;
  /** Per series id: dates of occurrences that exist as separate events or were cancelled. */
  implicitExdates: Map<string, string[]>;
}

/** Sorted guest list as JSON; compared as a whole. */
export interface Guest {
  name: string;
  email: string;
  organizer: boolean;
  status: string;
}

export function guestsJson(guests: Guest[]): string {
  if (guests.length === 0) {
    return '';
  }
  return JSON.stringify(guests.slice().sort((a: Guest, b: Guest) => a.email.localeCompare(b.email)));
}

export function eventTime(ev: GEvent): EventTime | undefined {
  if (ev.start?.date && ev.end?.date) {
    return { allDay: true, startDate: ev.start.date, endDate: ev.end.date, startMs: 0, endMs: 0 };
  }
  const start: number = Date.parse(ev.start?.dateTime ?? '');
  const end: number = Date.parse(ev.end?.dateTime ?? '');
  if (isNaN(start)) {
    return undefined;
  }
  return { allDay: false, startDate: '', endDate: '', startMs: start, endMs: isNaN(end) ? start : end };
}

/** "Original start" of a changed or cancelled occurrence, as an exception date. */
export function originalExdate(ev: GEvent): string {
  const o: GEventTime | undefined = ev.originalStartTime;
  if (o?.date) {
    return o.date.replace(/-/g, '');
  }
  const ms: number = Date.parse(o?.dateTime ?? '');
  return isNaN(ms) ? '' : utcStamp(ms);
}

export function recurrenceOf(ev: GEvent, ctx: CalendarContext, allDay: boolean): Recurrence {
  return fromRecurrenceLines(ev.recurrence ?? [], ev.start?.timeZone || ctx.timeZone, allDay);
}

function meetingLink(ev: GEvent): string {
  if (ev.hangoutLink) {
    return ev.hangoutLink;
  }
  const video: GEntryPoint | undefined = (ev.conferenceData?.entryPoints ?? [])
    .find((p: GEntryPoint) => p.entryPointType === 'video');
  return video?.uri ?? '';
}

export function fromGoogle(ev: GEvent, ref: string, ctx: CalendarContext): SyncData {
  const data: SyncData = emptyEvent();
  data.scalars[E_REF] = ref;
  data.scalars[E_TITLE] = clean(ev.summary);
  data.scalars[E_LOCATION] = clean(ev.location);
  data.scalars[E_DESCRIPTION] = clean(ev.description);
  const time: EventTime | undefined = eventTime(ev);
  if (time) {
    data.scalars[E_TIME] = encodeTime(time);
    data.scalars[E_TIME_ZONE] = time.allDay ? '' : (ev.start?.timeZone || ctx.timeZone);
  }
  const allDay: boolean = time?.allDay ?? false;
  if (!ev.recurringEventId) {
    const rec: Recurrence = recurrenceOf(ev, ctx, allDay);
    data.scalars[E_RRULE] = rec.rrule;
    const implicit: string[] = ctx.implicitExdates.get(ev.id ?? '') ?? [];
    data.lists[E_EXDATES] = rec.rrule === '' ? [] : exdateItems(rec.exdates.concat(implicit), ctx.windowStart);
  }
  const reminders: number[] = ev.reminders?.useDefault !== false ? (allDay ? [] : ctx.defaultReminders) :
    (ev.reminders?.overrides ?? []).map((r: GReminder) => r.minutes ?? NaN);
  data.scalars[E_REMINDERS] = sortedMinutes(reminders);
  data.scalars[E_ATTENDEES] = guestsJson((ev.attendees ?? []).filter((a: GAttendee) => !a.resource && a.email)
    .map((a: GAttendee): Guest => {
      return {
        name: clean(a.displayName) || (a.email as string),
        email: a.email as string,
        organizer: a.organizer === true,
        status: a.responseStatus ?? ''
      };
    }));
  data.scalars[E_MEETING] = meetingLink(ev);
  return data;
}

function toGoogleTime(t: EventTime, timeZone: string, end: boolean): GEventTime {
  if (t.allDay) {
    // Google needs the end after the start, even for a zero-length all-day event.
    const date: string = end ? (t.endDate > t.startDate ? t.endDate : addDays(t.startDate, 1)) : t.startDate;
    return { date: date };
  }
  return { dateTime: new Date(end ? Math.max(t.endMs, t.startMs) : t.startMs).toISOString(), timeZone: timeZone };
}

/**
 * Builds a create or patch body that contains only `fields`. Exception dates
 * older than the sync window, and those that exist as separate occurrences on
 * Google, are kept as they are.
 */
export function toGoogle(data: SyncData, fields: string[], original: GEvent, ctx: CalendarContext): GEvent {
  const ev: GEvent = {};
  const has = (f: string): boolean => fields.includes(f);
  if (has(E_TITLE)) {
    ev.summary = data.scalars[E_TITLE];
  }
  if (has(E_LOCATION)) {
    ev.location = data.scalars[E_LOCATION];
  }
  if (has(E_DESCRIPTION)) {
    ev.description = data.scalars[E_DESCRIPTION];
  }
  const time: EventTime = decodeTime(data.scalars[E_TIME]);
  const timeZone: string = data.scalars[E_TIME_ZONE] || original.start?.timeZone || ctx.timeZone;
  // Google requires a time zone on repeating events, so time and rule travel together.
  if (has(E_TIME) || has(E_TIME_ZONE) || ((has(E_RRULE) || has(E_EXDATES)) && data.scalars[E_RRULE] !== '')) {
    ev.start = toGoogleTime(time, timeZone, false);
    ev.end = toGoogleTime(time, timeZone, true);
  }
  if ((has(E_RRULE) || has(E_EXDATES)) && !original.recurringEventId) {
    const old: Recurrence = recurrenceOf(original, ctx, time.allDay);
    const implicit: string[] = ctx.implicitExdates.get(original.id ?? '') ?? [];
    const kept: string[] = old.exdates.filter((x: string) => exdateMs(x) < ctx.windowStart);
    const own: string[] = data.lists[E_EXDATES].map((i: Item) => i.value).filter((x: string) => !implicit.includes(x));
    ev.recurrence = toRecurrenceLines(data.scalars[E_RRULE], Array.from(new Set(kept.concat(own))), time.allDay);
  }
  if (has(E_REMINDERS)) {
    const minutes: number[] = minutesList(data.scalars[E_REMINDERS]).slice(0, 5);
    ev.reminders = {
      useDefault: false,
      overrides: minutes.map((m: number): GReminder => {
        return { method: 'popup', minutes: m };
      })
    };
  }
  return ev;
}
