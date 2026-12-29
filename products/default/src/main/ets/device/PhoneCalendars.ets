import { abilityAccessCtrl, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { calendarManager } from '@kit.CalendarKit';
import { i18n } from '@kit.LocalizationKit';
import { setOffsetProvider } from '../calendar/TimeZones';
import { PHONE_EVENT_KEYS } from '../calendar/PhoneEventMapper';

/**
 * Normal (not restricted) permissions: with them an app fully manages only
 * the calendars it created itself, which is all this app needs.
 */
const PERMISSIONS: Permissions[] = ['ohos.permission.READ_CALENDAR', 'ohos.permission.WRITE_CALENDAR'];
const NAME_PREFIX: string = 'google:';
/** Far enough ahead to cover every event. */
const END_OF_TIME: number = Date.UTC(2200, 0, 1);

export interface PhoneCalendar {
  calendar: calendarManager.Calendar;
  /** Just created: there can be no events from earlier syncs in it. */
  created: boolean;
}

export class PhoneCalendars {
  private readonly context: common.UIAbilityContext;
  private readonly manager: calendarManager.CalendarManager;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
    this.manager = calendarManager.getCalendarManager(context);
    setOffsetProvider((timeZone: string, utcMs: number): number =>
      timeZone === '' ? -new Date(utcMs).getTimezoneOffset() * 60000 : i18n.getTimeZone(timeZone).getOffset(utcMs));
  }

  static systemTimeZone(): string {
    return i18n.getTimeZone().getID();
  }

  async requestAccess(): Promise<boolean> {
    const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const answer: PermissionRequestResult = await atManager.requestPermissionsFromUser(this.context, PERMISSIONS);
    if (answer.authResults.every((r: number) => r === 0)) {
      return true;
    }
    const shown: boolean = (answer.dialogShownResults ?? []).some((s: boolean) => s);
    if (shown || answer.authResults.includes(2)) {
      return false;
    }
    const settings: abilityAccessCtrl.GrantStatus[] =
      await atManager.requestPermissionOnSetting(this.context, PERMISSIONS);
    return settings.every((s: abilityAccessCtrl.GrantStatus) => s === 0);
  }

  private account(googleId: string, displayName: string): calendarManager.CalendarAccount {
    return { name: NAME_PREFIX + googleId, type: calendarManager.CalendarType.LOCAL, displayName: displayName };
  }

  private async find(googleId: string): Promise<calendarManager.Calendar | undefined> {
    const all: calendarManager.Calendar[] = await this.manager.getAllCalendars();
    return all.find((c: calendarManager.Calendar) => c.getAccount().name === NAME_PREFIX + googleId);
  }

  /** The phone calendar that mirrors a Google calendar, created if needed. */
  async ensure(googleId: string, displayName: string, color: string): Promise<PhoneCalendar> {
    const existing: calendarManager.Calendar | undefined = await this.find(googleId);
    if (existing) {
      return { calendar: existing, created: false };
    }
    const calendar: calendarManager.Calendar =
      await this.manager.createCalendar(this.account(googleId, `${displayName} (Google)`));
    await calendar.setConfig({ enableReminder: true, color: color || '#4285F4' });
    return { calendar: calendar, created: true };
  }

  /** Removes the phone copy of a Google calendar. Google is not touched. */
  async remove(googleId: string): Promise<void> {
    const existing: calendarManager.Calendar | undefined = await this.find(googleId);
    if (existing) {
      await this.manager.deleteCalendar(existing);
    }
  }

  async events(calendar: calendarManager.Calendar): Promise<Map<number, calendarManager.Event>> {
    const result: Map<number, calendarManager.Event> = new Map();
    const keys: (keyof calendarManager.Event)[] = PHONE_EVENT_KEYS as (keyof calendarManager.Event)[];
    const events: calendarManager.Event[] =
      await calendar.getEvents(calendarManager.EventFilter.filterByTime(0, END_OF_TIME), keys);
    events.forEach((e: calendarManager.Event) => {
      if (e.id !== undefined && e.id > 0) {
        result.set(e.id, e);
      }
    });
    return result;
  }
}
