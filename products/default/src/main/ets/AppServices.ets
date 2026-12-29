import { common } from '@kit.AbilityKit';
import { CALENDAR_SCOPE, CONTACTS_SCOPE } from './config/GoogleConfig';
import { DeviceContacts } from './device/DeviceContacts';
import { PhoneCalendars } from './device/PhoneCalendars';
import { CalendarApi } from './google/CalendarApi';
import { GoogleAuth } from './google/GoogleAuth';
import { PeopleApi } from './google/PeopleApi';
import { MODE_TWO_WAY } from './model/SyncData';
import { SyncStore } from './store/SyncStore';
import { CalendarSync, SelectedCalendar } from './sync/CalendarSync';
import { ContactSync } from './sync/ContactSync';
import { initStrings, tr } from './util/Strings';

const CONTACTS_MODE: string = 'contactsMode';
const CALENDAR_MODE: string = 'calendarMode';
const CALENDARS: string = 'calendars';

/** Keys in AppStorage that every tab reacts to. */
export const KEY_READY: string = 'ready';
export const KEY_BUSY: string = 'busy';
/** Bumped whenever sign-in state or settings change. */
export const KEY_VERSION: string = 'version';

/** Everything the screens use, created once. */
export class AppServices {
  private static instance?: AppServices;
  readonly store: SyncStore;
  readonly auth: GoogleAuth;
  readonly contacts: DeviceContacts;
  readonly calendars: PhoneCalendars;
  readonly contactSync: ContactSync;
  readonly calendarApi: CalendarApi;
  readonly calendarSync: CalendarSync;
  readonly context: common.UIAbilityContext;

  private constructor(context: common.UIAbilityContext, store: SyncStore) {
    this.context = context;
    initStrings(context.resourceManager);
    this.store = store;
    this.auth = new GoogleAuth(store);
    this.contacts = new DeviceContacts(context);
    this.calendars = new PhoneCalendars(context);
    this.contactSync = new ContactSync(store, new PeopleApi(this.auth), this.contacts);
    this.calendarApi = new CalendarApi(this.auth);
    this.calendarSync = new CalendarSync(store, this.calendarApi, this.calendars);
  }

  static async init(context: common.UIAbilityContext): Promise<AppServices> {
    if (!AppServices.instance) {
      AppServices.instance = new AppServices(context, await SyncStore.open(context));
    }
    return AppServices.instance;
  }

  /** Only valid once `KEY_READY` is true. */
  static get(): AppServices {
    return AppServices.instance as AppServices;
  }

  static changed(): void {
    AppStorage.setOrCreate<number>(KEY_VERSION, (AppStorage.get<number>(KEY_VERSION) ?? 0) + 1);
  }

  canSyncContacts(): boolean {
    return this.auth.hasScope(CONTACTS_SCOPE);
  }

  canSyncCalendar(): boolean {
    return this.auth.hasScope(CALENDAR_SCOPE);
  }

  contactsMode(): string {
    return this.store.get(CONTACTS_MODE) || MODE_TWO_WAY;
  }

  setContactsMode(mode: string): void {
    this.store.set(CONTACTS_MODE, mode);
    AppServices.changed();
  }

  calendarMode(): string {
    return this.store.get(CALENDAR_MODE) || MODE_TWO_WAY;
  }

  setCalendarMode(mode: string): void {
    this.store.set(CALENDAR_MODE, mode);
    AppServices.changed();
  }

  selectedCalendars(): SelectedCalendar[] {
    const json: string = this.store.get(CALENDARS);
    return json === '' ? [] : JSON.parse(json) as SelectedCalendar[];
  }

  setSelectedCalendars(list: SelectedCalendar[]): void {
    this.store.set(CALENDARS, JSON.stringify(list));
    AppServices.changed();
  }

  lastSync(key: string): string {
    const time: string = this.store.get(key);
    return time === '' ? '' : new Date(Number(time)).toLocaleString();
  }
}

/** Runs one operation at a time across all tabs. Returns the error message, or ''. */
export async function exclusive(action: () => Promise<void>): Promise<string> {
  if (AppStorage.get<boolean>(KEY_BUSY)) {
    return '';
  }
  AppStorage.setOrCreate<boolean>(KEY_BUSY, true);
  try {
    await action();
    return '';
  } catch (e) {
    return (e as Error).message || tr('error_generic');
  } finally {
    AppStorage.setOrCreate<boolean>(KEY_BUSY, false);
    AppServices.changed();
  }
}

export const MODES: string[] = [MODE_TWO_WAY, 'to-device', 'to-google', 'off'];
const MODE_NAMES: string[] = ['mode_two_way', 'mode_to_device', 'mode_to_google', 'mode_off'];

/** In the same order as MODES, in the device language. */
export function modeLabels(): string[] {
  return MODE_NAMES.map((n: string) => tr(n));
}

export function modeLabel(mode: string): string {
  return tr(MODE_NAMES[Math.max(0, MODES.indexOf(mode))]);
}
