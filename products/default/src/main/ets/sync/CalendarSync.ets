import { calendarManager } from '@kit.CalendarKit';
import {
  E_REF, EVENT_FIELDS, eventKeys, eventTitle, GOOGLE_EDITABLE, lastEnd, noEvent, REF_EDITABLE, REF_READ_ONLY,
  sameEvent
} from '../calendar/EventData';
import { CalendarContext, fromGoogle, originalExdate, recurrenceOf, toGoogle } from '../calendar/GoogleEventMapper';
import { fromPhone, toPhone } from '../calendar/PhoneEventMapper';
import { PhoneCalendar, PhoneCalendars } from '../device/PhoneCalendars';
import { CalendarApi } from '../google/CalendarApi';
import { GCalendarEntry, GEvent, GReminder } from '../google/CalendarTypes';
import { MODE_OFF, MODE_TO_DEVICE, MODE_TO_GOOGLE, SyncData } from '../model/SyncData';
import { SyncStore } from '../store/SyncStore';
import { DeviceEntry, GoogleEntry, Link, makePlan, PlanRules, SyncPlan, UpdateOp } from './Planner';
import { StepRunner } from './StepRunner';

const DAY_MS: number = 24 * 3600 * 1000;
/** Events that ended before this are left alone. */
const PAST_DAYS: number = 90;
/** How far ahead occurrences of rules the phone cannot represent are copied. */
const EXPAND_DAYS: number = 365;

export const LAST_CALENDAR_SYNC: string = 'lastSyncCalendar';

/** A Google calendar the user chose to sync. */
export interface SelectedCalendar {
  id: string;
  name: string;
  color: string;
  /** The user may only read it on Google (shared calendars, holidays, ...). */
  readOnly: boolean;
  timeZone: string;
  defaultReminders: number[];
}

export function toSelected(c: GCalendarEntry): SelectedCalendar {
  return {
    id: c.id,
    name: c.summaryOverride || c.summary || c.id,
    color: c.backgroundColor ?? '',
    readOnly: c.accessRole !== 'owner' && c.accessRole !== 'writer',
    timeZone: c.timeZone ?? '',
    defaultReminders: (c.defaultReminders ?? []).map((r: GReminder) => r.minutes ?? 0)
  };
}

/** One set of links: editable events, or events only copied to the phone. */
export interface PreparedSet {
  kind: string;
  plan: SyncPlan;
}

export interface PreparedCalendar {
  calendar: SelectedCalendar;
  phone: calendarManager.Calendar;
  phoneEvents: Map<number, calendarManager.Event>;
  googleEvents: Map<string, GEvent>;
  context: CalendarContext;
  sets: PreparedSet[];
}

export function linkKind(calendarId: string, readOnly: boolean): string {
  return (readOnly ? 'calr:' : 'cal:') + calendarId;
}

function eventRules(mode: string): PlanRules {
  return {
    fields: EVENT_FIELDS,
    mode: mode,
    keys: eventKeys,
    isSame: sameEvent,
    isBlank: noEvent,
    title: eventTitle
  };
}

function idOf(ref: string): string {
  return ref.substring(2);
}

export class CalendarSync {
  private readonly store: SyncStore;
  private readonly api: CalendarApi;
  private readonly phone: PhoneCalendars;

  constructor(store: SyncStore, api: CalendarApi, phone: PhoneCalendars) {
    this.store = store;
    this.api = api;
    this.phone = phone;
  }

  /** Reads both sides of one calendar and plans the changes. Creates the phone calendar if needed. */
  async prepare(calendar: SelectedCalendar, mode: string): Promise<PreparedCalendar | undefined> {
    // A calendar the user cannot edit on Google can only be copied to the phone.
    const editableMode: string = !calendar.readOnly ? mode : (mode === MODE_TO_GOOGLE ? MODE_OFF : MODE_TO_DEVICE);
    const copyMode: string = mode === MODE_TO_GOOGLE || mode === MODE_OFF ? MODE_OFF : MODE_TO_DEVICE;
    if (editableMode === MODE_OFF && copyMode === MODE_OFF) {
      return undefined;
    }
    const phone: PhoneCalendar = await this.phone.ensure(calendar.id, calendar.name, calendar.color);
    if (phone.created) {
      // Links into a calendar that no longer exists would look like deletions.
      this.store.clearLinks(linkKind(calendar.id, false));
      this.store.clearLinks(linkKind(calendar.id, true));
    }
    const windowStart: number = new Date(new Date().toDateString()).getTime() - PAST_DAYS * DAY_MS;
    const context: CalendarContext = {
      timeZone: calendar.timeZone || PhoneCalendars.systemTimeZone(),
      defaultReminders: calendar.defaultReminders,
      windowStart: windowStart,
      implicitExdates: new Map()
    };

    const listed: GEvent[] = (await this.api.listEvents(calendar.id, windowStart))
      .filter((e: GEvent) => e.id && e.eventType !== 'workingLocation');
    const masters: Map<string, GEvent> = new Map();
    listed.filter((e: GEvent) => !e.recurringEventId).forEach((e: GEvent) => {
      masters.set(e.id as string, e);
    });
    // Changed and cancelled occurrences are hidden in their series on the phone.
    listed.filter((e: GEvent) => e.recurringEventId).forEach((e: GEvent) => {
      const list: string[] = context.implicitExdates.get(e.recurringEventId as string) ?? [];
      list.push(originalExdate(e));
      context.implicitExdates.set(e.recurringEventId as string, list);
    });

    const googleEvents: Map<string, GEvent> = new Map();
    const editable: GoogleEntry[] = [];
    const copies: GoogleEntry[] = [];
    const add = (ev: GEvent, readOnly: boolean): void => {
      const ref: string = (readOnly ? REF_READ_ONLY : REF_EDITABLE) + (ev.id as string);
      googleEvents.set(ref, ev);
      (readOnly ? copies : editable).push({ remoteId: ref, data: fromGoogle(ev, ref, context) });
    };
    const unsupported: Set<string> = new Set();
    for (const ev of listed) {
      if (ev.status === 'cancelled') {
        continue;
      }
      const series: GEvent | undefined = ev.recurringEventId ? masters.get(ev.recurringEventId) : undefined;
      const allDay: boolean = !!ev.start?.date;
      if (!ev.recurringEventId && !recurrenceOf(ev, context, allDay).supported) {
        // The phone cannot repeat it this way: copy the occurrences one by one.
        unsupported.add(ev.id as string);
        if (copyMode !== MODE_OFF) {
          const until: number = Date.now() + EXPAND_DAYS * DAY_MS;
          (await this.api.instances(calendar.id, ev.id as string, windowStart, until))
            .filter((i: GEvent) => i.status !== 'cancelled').forEach((i: GEvent) => add(i, true));
        }
        continue;
      }
      if (series && unsupported.has(series.id as string)) {
        continue;
      }
      const othersEvent: boolean = ev.organizer?.self === false && (ev.attendees ?? []).length > 0;
      const special: boolean = ev.eventType !== undefined && ev.eventType !== 'default';
      add(ev, calendar.readOnly || othersEvent || special);
    }
    // Occurrences listed before their unsupported series was seen.
    const editableFiltered: GoogleEntry[] = editable.filter((g: GoogleEntry) => {
      const ev: GEvent = googleEvents.get(g.remoteId) as GEvent;
      return !(ev.recurringEventId && unsupported.has(ev.recurringEventId));
    });

    const phoneEvents: Map<number, calendarManager.Event> = await this.phone.events(phone.calendar);
    const deviceEditable: DeviceEntry[] = [];
    const deviceCopies: DeviceEntry[] = [];
    const systemZone: string = PhoneCalendars.systemTimeZone();
    phoneEvents.forEach((e: calendarManager.Event, id: number) => {
      const entry: DeviceEntry = { id: id, data: fromPhone(e, systemZone, windowStart) };
      ((e.identifier ?? '').startsWith(REF_READ_ONLY) ? deviceCopies : deviceEditable).push(entry);
    });

    const sets: PreparedSet[] = [];
    if (editableMode !== MODE_OFF) {
      sets.push(await this.planSet(calendar, linkKind(calendar.id, false), editableMode, deviceEditable,
        editableFiltered, googleEvents, context, true));
    }
    if (copyMode !== MODE_OFF) {
      sets.push(await this.planSet(calendar, linkKind(calendar.id, true), copyMode, deviceCopies, copies,
        googleEvents, context, false));
    }
    return {
      calendar: calendar,
      phone: phone.calendar,
      phoneEvents: phoneEvents,
      googleEvents: googleEvents,
      context: context,
      sets: sets
    };
  }

  private async planSet(calendar: SelectedCalendar, kind: string, mode: string, device: DeviceEntry[],
    google: GoogleEntry[], googleEvents: Map<string, GEvent>, context: CalendarContext,
    verify: boolean): Promise<PreparedSet> {
    const links: Link[] = this.store.links(kind);
    const present: Set<string> = new Set(google.map((g: GoogleEntry) => g.remoteId));
    const unknown: Set<string> = new Set();
    for (const link of links.filter((l: Link) => !present.has(l.remoteId))) {
      // Long past: neither listed by Google nor worth checking again.
      if (Math.max(lastEnd(link.deviceBase), lastEnd(link.googleBase)) < context.windowStart) {
        unknown.add(link.remoteId);
        continue;
      }
      if (!verify) {
        continue;
      }
      // Not listed although recent: deleted, or a series whose first part is old.
      const ev: GEvent | undefined = await this.api.getEvent(calendar.id, idOf(link.remoteId));
      if (ev) {
        googleEvents.set(link.remoteId, ev);
        google.push({ remoteId: link.remoteId, data: fromGoogle(ev, link.remoteId, context) });
      }
    }
    return { kind: kind, plan: makePlan(links, device, google, unknown, eventRules(mode)) };
  }

  async apply(prepared: PreparedCalendar, runner: StepRunner): Promise<void> {
    for (const set of prepared.sets) {
      await this.applySet(prepared, set, runner);
    }
  }

  private async applySet(p: PreparedCalendar, set: PreparedSet, runner: StepRunner): Promise<void> {
    const plan: SyncPlan = set.plan;
    const written: Link[] = [];
    const calendarId: string = p.calendar.id;
    plan.dropLinks.forEach((l: Link) => {
      this.store.removeLink(set.kind, l.remoteId);
    });
    try {
      for (const op of plan.updates) {
        await runner.step(() => this.applyUpdate(p, set.kind, op, written));
      }
      for (const entry of plan.createOnGoogle) {
        await runner.step(async () => {
          const body: GEvent = toGoogle(entry.data, GOOGLE_EDITABLE, {}, p.context);
          const created: GEvent = await this.api.insert(calendarId, body);
          const ref: string = REF_EDITABLE + (created.id as string);
          const link: Link = {
            remoteId: ref,
            localId: entry.id,
            deviceBase: entry.data,
            googleBase: fromGoogle(created, ref, p.context),
            staleEtag: ''
          };
          // Tag the phone event, so it pairs up again even if the links are lost.
          const original: calendarManager.Event = p.phoneEvents.get(entry.id) as calendarManager.Event;
          entry.data.scalars[E_REF] = ref;
          await p.phone.updateEvent(toPhone(entry.data, [], original, p.context.windowStart));
          this.store.saveLink(set.kind, link);
          written.push(link);
        });
      }
      for (const entry of plan.createOnDevice) {
        await runner.step(async () => {
          const id: number = await p.phone.addEvent(toPhone(entry.data, [], undefined, p.context.windowStart));
          const link: Link = {
            remoteId: entry.remoteId,
            localId: id,
            deviceBase: entry.data,
            googleBase: entry.data,
            staleEtag: ''
          };
          this.store.saveLink(set.kind, link);
          written.push(link);
        });
      }
      for (const op of plan.deleteOnGoogle) {
        await runner.step(async () => {
          await this.api.remove(calendarId, idOf(op.link.remoteId));
          this.store.removeLink(set.kind, op.link.remoteId);
        });
      }
      for (const op of plan.deleteOnDevice) {
        await runner.step(async () => {
          await p.phone.deleteEvent(op.link.localId);
          this.store.removeLink(set.kind, op.link.remoteId);
        });
      }
    } finally {
      await this.rememberStoredState(p, set.kind, written);
    }
  }

  private async applyUpdate(p: PreparedCalendar, kind: string, op: UpdateOp, written: Link[]): Promise<void> {
    const link: Link = {
      remoteId: op.link.remoteId,
      localId: op.link.localId,
      deviceBase: op.device.data,
      googleBase: op.google.data,
      staleEtag: ''
    };
    const googleChanges: string[] = op.merged.googleChanges.filter((f: string) => GOOGLE_EDITABLE.includes(f));
    if (googleChanges.length > 0) {
      const original: GEvent = p.googleEvents.get(link.remoteId) as GEvent;
      const body: GEvent = toGoogle(op.merged.google, googleChanges, original, p.context);
      const updated: GEvent =
        await this.api.patch(p.calendar.id, idOf(link.remoteId), body, original.etag ?? '');
      link.googleBase = fromGoogle(updated, link.remoteId, p.context);
    }
    const original: calendarManager.Event = p.phoneEvents.get(link.localId) as calendarManager.Event;
    const untagged: boolean = (original.identifier ?? '') !== link.remoteId;
    if (op.merged.deviceChanges.length > 0 || untagged) {
      op.merged.device.scalars[E_REF] = link.remoteId;
      await p.phone.updateEvent(toPhone(op.merged.device, op.merged.deviceChanges, original, p.context.windowStart));
      link.deviceBase = op.merged.device;
      written.push(link);
    }
    this.store.saveLink(kind, link);
  }

  /** Reads written phone events back, so the phone's own storage format is not taken for an edit. */
  private async rememberStoredState(p: PreparedCalendar, kind: string, written: Link[]): Promise<void> {
    if (written.length === 0) {
      return;
    }
    const events: Map<number, calendarManager.Event> = await this.phone.events(p.phone);
    const zone: string = PhoneCalendars.systemTimeZone();
    written.forEach((l: Link) => {
      const e: calendarManager.Event | undefined = events.get(l.localId);
      if (e) {
        l.deviceBase = fromPhone(e, zone, p.context.windowStart) as SyncData;
        this.store.saveLink(kind, l);
      }
    });
  }
}

export function stepCount(prepared: PreparedCalendar[]): number {
  let total: number = 0;
  prepared.forEach((p: PreparedCalendar) => {
    p.sets.forEach((s: PreparedSet) => {
      total += s.plan.updates.length + s.plan.createOnDevice.length + s.plan.createOnGoogle.length +
        s.plan.deleteOnDevice.length + s.plan.deleteOnGoogle.length;
    });
  });
  return total;
}

