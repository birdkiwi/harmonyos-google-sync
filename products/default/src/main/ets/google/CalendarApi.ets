import { HttpError, send } from '../util/Http';
import { GoogleAuth } from './GoogleAuth';
import { GCalendarEntry, GCalendarList, GEvent, GEventList } from './CalendarTypes';

const BASE: string = 'https://www.googleapis.com/calendar/v3/';
/** Changes made here are never announced to guests by email. */
const QUIET: string = 'sendUpdates=none';

function eventsPath(calendarId: string): string {
  return `calendars/${encodeURIComponent(calendarId)}/events`;
}

export class CalendarApi {
  private readonly auth: GoogleAuth;

  constructor(auth: GoogleAuth) {
    this.auth = auth;
  }

  async listCalendars(): Promise<GCalendarEntry[]> {
    const all: GCalendarEntry[] = [];
    let pageToken: string = '';
    do {
      const page: string = pageToken === '' ? '' : `&pageToken=${encodeURIComponent(pageToken)}`;
      const list: GCalendarList = JSON.parse(await this.call('GET',
        `users/me/calendarList?minAccessRole=reader&maxResults=250${page}`, '', true)) as GCalendarList;
      (list.items ?? []).forEach((c: GCalendarEntry) => {
        all.push(c);
      });
      pageToken = list.nextPageToken ?? '';
    } while (pageToken !== '');
    return all;
  }

  /**
   * Events ending after `timeMin`, repeating ones as a single series plus its
   * changed and cancelled occurrences.
   */
  async listEvents(calendarId: string, timeMin: number): Promise<GEvent[]> {
    const query: string = `timeMin=${encodeURIComponent(new Date(timeMin).toISOString())}` +
      '&singleEvents=false&showDeleted=true&maxResults=2500';
    return this.pages(`${eventsPath(calendarId)}?${query}`);
  }

  /** Occurrences of one series, for rules the phone cannot represent. */
  async instances(calendarId: string, eventId: string, timeMin: number, timeMax: number): Promise<GEvent[]> {
    const query: string = `timeMin=${encodeURIComponent(new Date(timeMin).toISOString())}` +
      `&timeMax=${encodeURIComponent(new Date(timeMax).toISOString())}&maxResults=2500`;
    return this.pages(`${eventsPath(calendarId)}/${encodeURIComponent(eventId)}/instances?${query}`);
  }

  /** undefined when the event no longer exists. */
  async getEvent(calendarId: string, eventId: string): Promise<GEvent | undefined> {
    try {
      const event: GEvent = JSON.parse(await this.call('GET',
        `${eventsPath(calendarId)}/${encodeURIComponent(eventId)}`, '', true)) as GEvent;
      return event.status === 'cancelled' ? undefined : event;
    } catch (e) {
      if (e instanceof HttpError && (e.status === 404 || e.status === 410)) {
        return undefined;
      }
      throw e as Error;
    }
  }

  async insert(calendarId: string, event: GEvent): Promise<GEvent> {
    return JSON.parse(await this.call('POST', `${eventsPath(calendarId)}?${QUIET}`, JSON.stringify(event),
      false)) as GEvent;
  }

  /** Fails with 412 if the event changed since `etag` was read. */
  async patch(calendarId: string, eventId: string, event: GEvent, etag: string): Promise<GEvent> {
    return JSON.parse(await this.call('PATCH', `${eventsPath(calendarId)}/${encodeURIComponent(eventId)}?${QUIET}`,
      JSON.stringify(event), true, etag)) as GEvent;
  }

  async remove(calendarId: string, eventId: string): Promise<void> {
    try {
      await this.call('DELETE', `${eventsPath(calendarId)}/${encodeURIComponent(eventId)}?${QUIET}`, '', true);
    } catch (e) {
      if (!(e instanceof HttpError && (e.status === 404 || e.status === 410))) {
        throw e as Error;
      }
    }
  }

  private async pages(path: string): Promise<GEvent[]> {
    const all: GEvent[] = [];
    let pageToken: string = '';
    do {
      const page: string = pageToken === '' ? '' : `&pageToken=${encodeURIComponent(pageToken)}`;
      const list: GEventList = JSON.parse(await this.call('GET', path + page, '', true)) as GEventList;
      (list.items ?? []).forEach((e: GEvent) => {
        all.push(e);
      });
      pageToken = list.nextPageToken ?? '';
    } while (pageToken !== '');
    return all;
  }

  private async call(method: string, path: string, body: string, idempotent: boolean,
    etag: string = ''): Promise<string> {
    const headers: Record<string, string> = {
      'Authorization': `Bearer ${await this.auth.getAccessToken()}`,
      'Content-Type': 'application/json'
    };
    if (etag !== '') {
      headers['If-Match'] = etag;
    }
    return send(method, BASE + path, headers, body, idempotent);
  }
}
