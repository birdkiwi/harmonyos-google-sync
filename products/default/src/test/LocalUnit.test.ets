import { describe, expect, it } from '@ohos/hypium';
import { CONTACT_FIELDS, emptyContact, encodeName } from '../main/ets/model/ContactData';
import { Item, MODE_TO_DEVICE, MODE_TO_GOOGLE, MODE_TWO_WAY, SyncData } from '../main/ets/model/SyncData';
import { merge, MergeResult } from '../main/ets/sync/Merge';
import { DeviceEntry, GoogleEntry, Link, makePlan, SyncPlan } from '../main/ets/sync/Planner';
import { contactRules } from '../main/ets/sync/ContactRules';
import { fromPerson, toPerson, updateMask } from '../main/ets/google/GoogleMapper';
import { GPerson } from '../main/ets/google/GoogleTypes';
import {
  fromPhoneRule, fromRecurrenceLines, normalizeRule, PhoneRule, Recurrence, toPhoneRule
} from '../main/ets/calendar/EventData';
import { CalendarContext, fromGoogle, toGoogle } from '../main/ets/calendar/GoogleEventMapper';
import { GEvent } from '../main/ets/google/CalendarTypes';
import { setOffsetProvider } from '../main/ets/calendar/TimeZones';

function person(name: string, phones: string[], note: string = ''): SyncData {
  const d: SyncData = emptyContact();
  d.scalars['name'] = encodeName({ prefix: '', given: '', middle: '', family: '', suffix: '', full: name });
  d.scalars['note'] = note;
  d.lists['phones'] = phones.map((p: string): Item => {
    return { value: p, label: 'mobile' };
  });
  return d;
}

function values(items: Item[]): string {
  return items.map((i: Item) => i.value).join('|');
}

function link(id: number, name: string, base: SyncData): Link {
  return { remoteId: name, localId: id, deviceBase: base, googleBase: base, staleEtag: '' };
}

function twoWay(db: SyncData, d: SyncData, gb: SyncData, g: SyncData): MergeResult {
  return merge(CONTACT_FIELDS, MODE_TWO_WAY, db, d, gb, g);
}

function plan(links: Link[], device: DeviceEntry[], google: GoogleEntry[], mode: string = MODE_TWO_WAY): SyncPlan {
  return makePlan(links, device, google, new Set<string>(), contactRules(mode));
}

/** Offsets from the JavaScript engine's own time zone database. */
function intlOffset(timeZone: string, utcMs: number): number {
  const parts: Intl.DateTimeFormatPart[] = new Intl.DateTimeFormat('en-US', {
    timeZone: timeZone === '' ? undefined : timeZone, hourCycle: 'h23', year: 'numeric', month: '2-digit',
    day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit'
  }).formatToParts(new Date(utcMs));
  const get = (type: string): number => Number(parts.find((p: Intl.DateTimeFormatPart) => p.type === type)?.value);
  const wall: number = Date.UTC(get('year'), get('month') - 1, get('day'), get('hour'), get('minute'), get('second'));
  return wall - Math.floor(utcMs / 1000) * 1000;
}

function calendarContext(): CalendarContext {
  return { timeZone: 'Europe/Berlin', defaultReminders: [10], windowStart: 0, implicitExdates: new Map() };
}

export default function localUnitTest() {
  describe('merge', () => {
    it('nothingChanged', 0, () => {
      const b: SyncData = person('Ann', ['111111']);
      const r: MergeResult = twoWay(b, b, b, b);
      expect(r.deviceChanges.length + r.googleChanges.length).assertEqual(0);
    });
    it('combinesEditsFromBothSides', 0, () => {
      const b: SyncData = person('Ann', ['111111']);
      const r: MergeResult = twoWay(b, person('Ann', ['111111', '222222']), b, person('Ann', ['111111', '333333'], 'hi'));
      expect(values(r.google.lists['phones'])).assertEqual('111111|333333|222222');
      expect(values(r.device.lists['phones'])).assertEqual('111111|222222|333333');
      expect(r.device.scalars['note']).assertEqual('hi');
    });
    it('googleWinsConflictAndBothSidesConverge', 0, () => {
      const b: SyncData = person('Ann', [], 'a');
      const r: MergeResult = twoWay(b, person('Ann', [], 'phone'), b, person('Ann', [], 'google'));
      expect(r.device.scalars['note']).assertEqual('google');
      expect(r.googleChanges.length).assertEqual(0);
    });
    it('editBeatsRemoval', 0, () => {
      const b: SyncData = person('Ann', ['111111'], 'a');
      const r: MergeResult = twoWay(b, person('Ann', ['111111'], 'edited'), b, person('Ann', []));
      expect(r.google.scalars['note']).assertEqual('edited');
      // Only the note was edited on the phone, so Google's removal of the number still applies.
      expect(values(r.device.lists['phones'])).assertEqual('');
    });
    it('removalPropagates', 0, () => {
      const b: SyncData = person('Ann', ['111111', '222222']);
      const r: MergeResult = twoWay(b, person('Ann', ['222222']), b, b);
      expect(values(r.google.lists['phones'])).assertEqual('222222');
      expect(r.deviceChanges.length).assertEqual(0);
    });
    it('labelConflictDoesNotSwapLabels', 0, () => {
      const b: SyncData = person('Ann', ['111111']);
      const d: SyncData = person('Ann', ['111111']);
      const g: SyncData = person('Ann', ['111111']);
      d.lists['phones'][0].label = 'home';
      g.lists['phones'][0].label = 'work';
      const r: MergeResult = twoWay(b, d, b, g);
      expect(r.device.lists['phones'][0].label).assertEqual('work');
      expect(r.google.lists['phones'][0].label).assertEqual('work');
      expect(r.googleChanges.length).assertEqual(0);
    });
    it('platformDifferencesAreNotEdits', 0, () => {
      const db: SyncData = person('Ann', ['8 916 123-45-67']);
      const gb: SyncData = person('Ann', ['+79161234567']);
      const r: MergeResult = twoWay(db, db, gb, gb);
      expect(r.deviceChanges.length + r.googleChanges.length).assertEqual(0);
    });
  });

  describe('oneWay', () => {
    it('googleToPhoneIgnoresPhoneEdits', 0, () => {
      const b: SyncData = person('Ann', ['111111'], 'a');
      const r: MergeResult = merge(CONTACT_FIELDS, MODE_TO_DEVICE, b, person('Ann', ['111111', '222222'], 'phone'),
        b, person('Ann', ['111111'], 'google'));
      expect(r.googleChanges.length).assertEqual(0);
      expect(r.device.scalars['note']).assertEqual('google');
      expect(values(r.device.lists['phones'])).assertEqual('111111|222222');
    });
    it('sourceRemovalWinsOverTargetEdit', 0, () => {
      const b: SyncData = person('Ann', ['111111']);
      const d: SyncData = person('Ann', ['111111']);
      d.lists['phones'][0].label = 'home';
      const r: MergeResult = merge(CONTACT_FIELDS, MODE_TO_DEVICE, b, d, b, person('Ann', []));
      expect(r.device.lists['phones'].length).assertEqual(0);
    });
    it('phoneToGoogleIgnoresGoogleEdits', 0, () => {
      const b: SyncData = person('Ann', [], 'a');
      const r: MergeResult = merge(CONTACT_FIELDS, MODE_TO_GOOGLE, b, person('Ann', [], 'phone'), b,
        person('Ann', ['333333'], 'google'));
      expect(r.deviceChanges.length).assertEqual(0);
      expect(r.google.scalars['note']).assertEqual('phone');
      expect(values(r.google.lists['phones'])).assertEqual('333333');
    });
    it('googleToPhonePlan', 0, () => {
      const a: SyncData = person('Ann', ['111111']);
      const b: SyncData = person('Bob', ['222222']);
      const p: SyncPlan = plan([link(1, 'people/a', a), link(2, 'people/b', b)],
        [{ id: 1, data: person('Ann', ['111111'], 'edited') }, { id: 3, data: person('Phone Only', ['333333']) }],
        [{ remoteId: 'people/b', data: b }], MODE_TO_DEVICE);
      // Ann is gone from Google: removed from the phone despite the edit.
      expect(p.deleteOnDevice.length).assertEqual(1);
      // Bob was deleted on the phone: stays deleted, Google untouched.
      expect(p.createOnDevice.length + p.deleteOnGoogle.length).assertEqual(0);
      // Phone-only contacts are not copied.
      expect(p.createOnGoogle.length).assertEqual(0);
    });
    it('phoneToGooglePlan', 0, () => {
      const a: SyncData = person('Ann', ['111111']);
      const p: SyncPlan = plan([link(1, 'people/a', a)], [],
        [{ remoteId: 'people/a', data: a }, { remoteId: 'people/z', data: person('Google Only', ['9']) }],
        MODE_TO_GOOGLE);
      expect(p.deleteOnGoogle.length).assertEqual(1);
      expect(p.createOnDevice.length).assertEqual(0);
    });
  });

  describe('plan', () => {
    it('firstSyncPairsAndCopies', 0, () => {
      const p: SyncPlan = plan([], [
        { id: 1, data: person('Иван Петров', ['8 916 123-45-67']) },
        { id: 2, data: person('Phone Only', ['222222']) }
      ], [
        { remoteId: 'people/a', data: person('Петров Иван', ['+7 916 123 45 67']) },
        { remoteId: 'people/b', data: person('Google Only', ['333333']) }
      ]);
      expect(p.updates.length).assertEqual(1);
      expect(p.updates[0].link.remoteId).assertEqual('people/a');
      expect(p.createOnGoogle.length).assertEqual(1);
      expect(p.createOnDevice.length).assertEqual(1);
    });
    it('sharedLandlineIsNotADuplicate', 0, () => {
      const p: SyncPlan = plan([], [{ id: 1, data: person('Ann', ['111111']) }],
        [{ remoteId: 'people/a', data: person('Bob', ['111111']) }]);
      expect(p.updates.length).assertEqual(0);
    });
    it('deletionsPropagate', 0, () => {
      const b: SyncData = person('Ann', ['111111']);
      const c: SyncData = person('Bob', ['222222']);
      const p: SyncPlan = plan([link(1, 'people/a', b), link(2, 'people/b', c)],
        [{ id: 1, data: b }], [{ remoteId: 'people/b', data: c }]);
      expect(p.deleteOnDevice.length).assertEqual(1);
      expect(p.deleteOnGoogle.length).assertEqual(1);
      expect(p.createOnDevice.length + p.createOnGoogle.length).assertEqual(0);
    });
    it('editedContactSurvivesDeletionElsewhere', 0, () => {
      const b: SyncData = person('Ann', ['111111']);
      const edited: SyncData = person('Ann', ['111111'], 'new');
      const fromPhone: SyncPlan = plan([link(1, 'people/a', b)], [{ id: 1, data: edited }], []);
      expect(fromPhone.createOnGoogle.length).assertEqual(1);
      expect(fromPhone.deleteOnDevice.length).assertEqual(0);
      const fromGoogleSide: SyncPlan = plan([link(1, 'people/a', b)], [], [{ remoteId: 'people/a', data: edited }]);
      expect(fromGoogleSide.createOnDevice.length).assertEqual(1);
      expect(fromGoogleSide.deleteOnGoogle.length).assertEqual(0);
    });
    it('newPhoneIdsAreNotDeletions', 0, () => {
      const b: SyncData = person('Ann', ['111111']);
      const p: SyncPlan = plan([link(1, 'people/a', b)], [{ id: 77, data: b }], [{ remoteId: 'people/a', data: b }]);
      expect(p.deleteOnGoogle.length).assertEqual(0);
      expect(p.updates[0].link.localId).assertEqual(77);
    });
    it('unreadableGoogleContactIsLeftAlone', 0, () => {
      const b: SyncData = person('Ann', ['111111']);
      const p: SyncPlan = makePlan([link(1, 'people/a', b)], [{ id: 1, data: b }], [], new Set<string>(['people/a']),
        contactRules(MODE_TWO_WAY));
      expect(p.deleteOnDevice.length + p.createOnGoogle.length + p.dropLinks.length).assertEqual(0);
    });
  });

  describe('googleMapper', () => {
    it('keepsDetailsItDoesNotSync', 0, () => {
      const raw: string = '{"resourceName":"people/a","etag":"e","organizations":[{"name":"Old","department":"R&D"}],' +
        '"phoneNumbers":[{"value":"111111","type":"mobile","metadata":{"primary":true}}]}';
      const original: GPerson = JSON.parse(raw) as GPerson;
      const data: SyncData = fromPerson(original);
      data.scalars['company'] = 'New';
      data.lists['phones'].push({ value: '222222', label: 'work' });
      const body: string = JSON.stringify(toPerson(data, ['company', 'phones'], original));
      expect(body).assertContain('"department":"R&D"');
      expect(body).assertContain('"name":"New"');
      expect(body).assertContain('"primary":true');
      expect(body).assertContain('222222');
      expect(updateMask(['company', 'title', 'phones'])).assertEqual('organizations,phoneNumbers');
    });
    it('yearlessBirthdayIsIgnored', 0, () => {
      expect(fromPerson({ birthdays: [{ date: { month: 5, day: 1 } }] }).scalars['birthday']).assertEqual('');
      expect(fromPerson({ birthdays: [{ date: { year: 1990, month: 5, day: 1 } }] }).scalars['birthday'])
        .assertEqual('1990-05-01');
    });
  });

  describe('recurrence', () => {
    it('normalizesEqualRulesTheSameWay', 0, () => {
      setOffsetProvider(intlOffset);
      const a: Recurrence = normalizeRule('BYDAY=WE,MO;FREQ=WEEKLY;INTERVAL=1;WKST=SU', 'Europe/Berlin', false);
      expect(a.rrule).assertEqual('FREQ=WEEKLY;BYDAY=MO,WE');
      expect(a.supported).assertEqual(true);
      const until: Recurrence = normalizeRule('FREQ=DAILY;UNTIL=20250110T090000', 'Europe/Berlin', false);
      expect(until.rrule).assertEqual('FREQ=DAILY;UNTIL=20250110T080000Z');
    });
    it('flagsRulesThePhoneCannotRepeat', 0, () => {
      expect(normalizeRule('FREQ=MONTHLY;BYDAY=-1FR', '', false).supported).assertEqual(false);
      expect(normalizeRule('FREQ=MONTHLY;BYSETPOS=1;BYDAY=MO', '', false).supported).assertEqual(false);
      expect(normalizeRule('FREQ=MONTHLY;BYDAY=2TU', '', false).supported).assertEqual(true);
      expect(fromRecurrenceLines(['RRULE:FREQ=DAILY', 'RDATE:20250101T100000Z'], '', false).supported)
        .assertEqual(false);
    });
    it('readsExceptionDatesInAnyTimeZone', 0, () => {
      const r: Recurrence = fromRecurrenceLines(['RRULE:FREQ=WEEKLY',
        'EXDATE;TZID=America/New_York:20250107T090000,20250114T090000'], 'Europe/Berlin', false);
      expect(r.exdates.join(',')).assertEqual('20250107T140000Z,20250114T140000Z');
      const allDay: Recurrence = fromRecurrenceLines(['RRULE:FREQ=YEARLY', 'EXDATE;VALUE=DATE:20250301'], '', true);
      expect(allDay.exdates.join(',')).assertEqual('20250301');
    });
    it('roundTripsThroughThePhoneFormat', 0, () => {
      const rules: string[] = ['FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,FR', 'FREQ=MONTHLY;BYDAY=2TU',
        'FREQ=YEARLY;BYMONTHDAY=15;BYMONTH=3', 'FREQ=DAILY;COUNT=5', 'FREQ=DAILY;UNTIL=20250110T080000Z'];
      rules.forEach((r: string) => {
        const phone: PhoneRule = toPhoneRule(r, false) as PhoneRule;
        expect(fromPhoneRule(phone, false)).assertEqual(r);
      });
      const weekly: PhoneRule = toPhoneRule('FREQ=WEEKLY;BYDAY=MO,SU', false) as PhoneRule;
      expect(JSON.stringify(weekly.daysOfWeek)).assertEqual('[1,7]');
      expect(fromPhoneRule(toPhoneRule('FREQ=DAILY;UNTIL=20250110', true), true))
        .assertEqual('FREQ=DAILY;UNTIL=20250110');
    });
  });

  describe('googleEvents', () => {
    it('readsTimedAndAllDayEvents', 0, () => {
      const timed: SyncData = fromGoogle({
        id: 'x', summary: ' Standup ', start: { dateTime: '2025-01-06T10:00:00+01:00', timeZone: 'Europe/Berlin' },
        end: { dateTime: '2025-01-06T10:15:00+01:00' }, recurrence: ['RRULE:FREQ=WEEKLY;BYDAY=MO'],
        reminders: { useDefault: true }
      }, 'e:x', calendarContext());
      expect(timed.scalars['title']).assertEqual('Standup');
      expect(timed.scalars['time']).assertEqual(`T|${Date.UTC(2025, 0, 6, 9)}|${Date.UTC(2025, 0, 6, 9, 15)}`);
      expect(timed.scalars['reminders']).assertEqual('10');
      expect(timed.scalars['rrule']).assertEqual('FREQ=WEEKLY;BYDAY=MO');
      const allDay: SyncData = fromGoogle({
        id: 'y', start: { date: '2025-03-01' }, end: { date: '2025-03-02' },
        reminders: { useDefault: false, overrides: [{ method: 'popup', minutes: 900 }] }
      }, 'e:y', calendarContext());
      expect(allDay.scalars['time']).assertEqual('D|2025-03-01|2025-03-02');
      expect(allDay.scalars['timeZone']).assertEqual('');
      expect(allDay.scalars['reminders']).assertEqual('900');
    });
    it('hidesChangedOccurrencesInTheSeries', 0, () => {
      const ctx: CalendarContext = calendarContext();
      ctx.implicitExdates.set('s', ['20250113T090000Z']);
      const series: GEvent = {
        id: 's', start: { dateTime: '2025-01-06T10:00:00+01:00' }, end: { dateTime: '2025-01-06T11:00:00+01:00' },
        recurrence: ['RRULE:FREQ=WEEKLY', 'EXDATE:20250120T090000Z']
      };
      const data: SyncData = fromGoogle(series, 'e:s', ctx);
      expect(values(data.lists['exdates'])).assertEqual('20250113T090000Z|20250120T090000Z');
      // A date skipped on the phone is written back; the changed occurrence stays its own event.
      data.lists['exdates'].push({ value: '20250127T090000Z', label: '' });
      const body: GEvent = toGoogle(data, ['exdates'], series, ctx);
      expect(JSON.stringify(body.recurrence))
        .assertEqual('["RRULE:FREQ=WEEKLY","EXDATE:20250120T090000Z,20250127T090000Z"]');
      expect(body.start?.timeZone).assertEqual('Europe/Berlin');
    });
  });
}
