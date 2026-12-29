import { calendarManager } from '@kit.CalendarKit';
import { clean, Item, SyncData } from '../model/SyncData';
import {
  decodeTime, E_ATTENDEES, E_DESCRIPTION, E_EXDATES, E_LOCATION, E_MEETING, E_REF, E_REMINDERS, E_RRULE, E_TIME,
  E_TIME_ZONE, E_TITLE, emptyEvent, encodeTime, EventTime, exdateItems, exdateMs, fromPhoneRule, minutesList,
  PhoneRule, sortedMinutes, toPhoneRule
} from './EventData';
import { Guest, guestsJson } from './GoogleEventMapper';
import { compactDate, expandDate, localMidnight, nearestLocalDate, utcStamp } from './TimeZones';

// Enum values of calendarManager, written out so this file loads in unit tests.
const EVENT_NORMAL: number = 0;
const SERVICE_MEETING: string = 'Meeting';
/** For all-day events the phone counts reminder minutes from 9:00, Google from midnight. */
const ALL_DAY_REMINDER_SHIFT: number = 9 * 60;
const DAY_MS: number = 24 * 3600 * 1000;

/** Fields to request; the repeat rule is not returned by default. */
export const PHONE_EVENT_KEYS: string[] = ['id', 'type', 'title', 'location', 'startTime', 'endTime', 'isAllDay',
  'attendee', 'timeZone', 'reminderTime', 'recurrenceRule', 'description', 'service', 'identifier'];

const STATUS_NAMES: string[] = ['needsAction', 'tentative', 'accepted', 'declined', 'needsAction'];

function phoneTime(ev: calendarManager.Event): EventTime {
  if (ev.isAllDay) {
    const start: string = nearestLocalDate(ev.startTime);
    let end: string = nearestLocalDate(ev.endTime);
    if (end <= start) {
      end = nearestLocalDate(ev.startTime + DAY_MS);
    }
    return { allDay: true, startDate: start, endDate: end, startMs: 0, endMs: 0 };
  }
  return { allDay: false, startDate: '', endDate: '', startMs: ev.startTime, endMs: ev.endTime };
}

function exdateValue(ms: number, allDay: boolean): string {
  return allDay ? compactDate(nearestLocalDate(ms)) : utcStamp(ms);
}

export function fromPhone(ev: calendarManager.Event, defaultTimeZone: string, windowStart: number): SyncData {
  const data: SyncData = emptyEvent();
  data.scalars[E_REF] = ev.identifier ?? '';
  data.scalars[E_TITLE] = clean(ev.title);
  data.scalars[E_LOCATION] = clean(ev.location?.location);
  data.scalars[E_DESCRIPTION] = clean(ev.description);
  const time: EventTime = phoneTime(ev);
  data.scalars[E_TIME] = encodeTime(time);
  data.scalars[E_TIME_ZONE] = time.allDay ? '' : (ev.timeZone || defaultTimeZone);
  const rule: PhoneRule | undefined = ev.recurrenceRule as PhoneRule | undefined;
  data.scalars[E_RRULE] = fromPhoneRule(rule, time.allDay);
  data.lists[E_EXDATES] = data.scalars[E_RRULE] === '' ? [] :
    exdateItems((rule?.excludedDates ?? []).filter((ms: number) => ms > 0)
      .map((ms: number) => exdateValue(ms, time.allDay)), windowStart);
  const shift: number = time.allDay ? ALL_DAY_REMINDER_SHIFT : 0;
  data.scalars[E_REMINDERS] = sortedMinutes((ev.reminderTime ?? []).map((m: number) => m - shift));
  data.scalars[E_ATTENDEES] = guestsJson((ev.attendee ?? []).map((a: calendarManager.Attendee): Guest => {
    return {
      name: clean(a.name) || a.email,
      email: a.email,
      organizer: a.role === calendarManager.AttendeeRole.ORGANIZER,
      status: a.status !== undefined ? STATUS_NAMES[a.status as number] ?? '' : ''
    };
  }));
  data.scalars[E_MEETING] = ev.service?.type === SERVICE_MEETING ? clean(ev.service.uri) : '';
  return data;
}

function phoneGuests(json: string): calendarManager.Attendee[] {
  if (json === '') {
    return [];
  }
  return (JSON.parse(json) as Guest[]).map((g: Guest): calendarManager.Attendee => {
    return {
      name: g.name,
      email: g.email,
      role: g.organizer ? calendarManager.AttendeeRole.ORGANIZER : calendarManager.AttendeeRole.PARTICIPANT,
      status: Math.max(0, STATUS_NAMES.indexOf(g.status)) as calendarManager.AttendeeStatus
    };
  });
}

/**
 * Builds the phone event with `fields` taken from `data`, everything else
 * carried over from `original`. Exception dates older than the sync window
 * are kept as they are.
 */
export function toPhone(data: SyncData, fields: string[], original: calendarManager.Event | undefined,
  windowStart: number): calendarManager.Event {
  const has = (f: string): boolean => original === undefined || fields.includes(f);
  const time: EventTime = decodeTime(data.scalars[E_TIME]);
  const ev: calendarManager.Event = {
    id: original?.id,
    type: original?.type ?? EVENT_NORMAL,
    title: original?.title,
    location: original?.location,
    startTime: original?.startTime ?? 0,
    endTime: original?.endTime ?? 0,
    isAllDay: original?.isAllDay,
    attendee: original?.attendee,
    timeZone: original?.timeZone,
    reminderTime: original?.reminderTime,
    recurrenceRule: original?.recurrenceRule,
    description: original?.description,
    service: original?.service,
    identifier: data.scalars[E_REF] || original?.identifier
  };
  if (has(E_TITLE)) {
    ev.title = data.scalars[E_TITLE];
  }
  if (has(E_LOCATION)) {
    ev.location = { location: data.scalars[E_LOCATION] };
  }
  if (has(E_DESCRIPTION)) {
    ev.description = data.scalars[E_DESCRIPTION];
  }
  if (has(E_TIME) || has(E_TIME_ZONE)) {
    ev.isAllDay = time.allDay;
    ev.startTime = time.allDay ? localMidnight(time.startDate) : time.startMs;
    ev.endTime = time.allDay ? localMidnight(time.endDate) : time.endMs;
    ev.timeZone = data.scalars[E_TIME_ZONE] || undefined;
  }
  if (has(E_REMINDERS) || has(E_TIME)) {
    const shift: number = time.allDay ? ALL_DAY_REMINDER_SHIFT : 0;
    ev.reminderTime = minutesList(data.scalars[E_REMINDERS]).map((m: number) => m + shift);
  }
  if (has(E_RRULE) || has(E_EXDATES) || has(E_TIME)) {
    const rule: PhoneRule | undefined = toPhoneRule(data.scalars[E_RRULE], time.allDay);
    if (rule) {
      const oldRule: PhoneRule | undefined = original?.recurrenceRule as PhoneRule | undefined;
      const kept: number[] = (oldRule?.excludedDates ?? []).filter((ms: number) => ms > 0 && ms < windowStart);
      const own: number[] = data.lists[E_EXDATES].map((i: Item) =>
        i.value.length === 8 ? localMidnight(expandDate(i.value)) : exdateMs(i.value));
      rule.excludedDates = Array.from(new Set(kept.concat(own)));
    }
    ev.recurrenceRule = rule as calendarManager.RecurrenceRule | undefined;
  }
  if (has(E_ATTENDEES)) {
    ev.attendee = phoneGuests(data.scalars[E_ATTENDEES]);
  }
  if (has(E_MEETING)) {
    const uri: string = data.scalars[E_MEETING];
    ev.service = uri === '' ? undefined : { type: calendarManager.ServiceType.MEETING, uri: uri };
  }
  return ev;
}
