import { contact } from '@kit.ContactsKit';
import { DeviceContacts } from '../device/DeviceContacts';
import { fromDevice } from '../device/DeviceMapper';
import { filledFields, fromPerson, toPerson, updateMask } from '../google/GoogleMapper';
import { GPerson } from '../google/GoogleTypes';
import { FetchedPeople, PeopleApi } from '../google/PeopleApi';
import { SyncData } from '../model/SyncData';
import { KIND_CONTACTS, SyncStore } from '../store/SyncStore';
import { contactRules } from './ContactRules';
import { DeleteOp, DeviceEntry, GoogleEntry, Link, makePlan, SyncPlan, UpdateOp } from './Planner';
import { Progress, StepRunner, SyncOutcome } from './StepRunner';
import { tr } from '../util/Strings';

const DELETED_MEMORY_MS: number = 60 * 60 * 1000;

export const LAST_CONTACT_SYNC: string = 'lastSync';

/** A plan together with the raw records it was made from. */
export interface PreparedContacts {
  plan: SyncPlan;
  device: Map<number, contact.Contact>;
  google: Map<string, GPerson>;
  firstSync: boolean;
}

export function stepCount(plan: SyncPlan): number {
  return plan.updates.length + plan.createOnDevice.length + plan.createOnGoogle.length +
    plan.deleteOnDevice.length + plan.deleteOnGoogle.length;
}

export class ContactSync {
  private readonly store: SyncStore;
  private readonly people: PeopleApi;
  private readonly contacts: DeviceContacts;

  constructor(store: SyncStore, people: PeopleApi, contacts: DeviceContacts) {
    this.store = store;
    this.people = people;
    this.contacts = contacts;
  }

  /** Reads both sides and works out the changes without writing anything. */
  async prepare(mode: string): Promise<PreparedContacts> {
    const links: Link[] = this.store.links(KIND_CONTACTS);
    const deleted: Set<string> = this.store.recentlyDeleted(DELETED_MEMORY_MS);
    const google: Map<string, GPerson> = new Map();
    (await this.people.listAll()).forEach((p: GPerson) => {
      if (p.resourceName && !deleted.has(p.resourceName)) {
        google.set(p.resourceName, p);
      }
    });

    // Google's list lags behind writes by minutes. Contacts that look deleted
    // or that still show the state before our own write are read directly.
    const doubtful: string[] = links.filter((l: Link) => {
      const p: GPerson | undefined = google.get(l.remoteId);
      return !p || (l.staleEtag !== '' && p.etag === l.staleEtag);
    }).map((l: Link) => l.remoteId);
    const fresh: FetchedPeople = await this.people.fetch(doubtful);
    const unknown: Set<string> = new Set();
    const linkedNames: Set<string> = new Set(links.map((l: Link) => l.remoteId));
    links.filter((l: Link) => doubtful.includes(l.remoteId)).forEach((l: Link) => {
      const p: GPerson | undefined = fresh.found.get(l.remoteId);
      google.delete(l.remoteId);
      if (p && p.resourceName === l.remoteId) {
        google.set(l.remoteId, p);
      } else if (p && p.resourceName) {
        // Merged into another contact on Google: follow it unless that one
        // already has its own phone contact, in which case this one is gone.
        if (!linkedNames.has(p.resourceName)) {
          this.store.removeLink(KIND_CONTACTS, l.remoteId);
          l.remoteId = p.resourceName;
          linkedNames.add(p.resourceName);
          this.store.saveLink(KIND_CONTACTS, l);
          google.set(p.resourceName, p);
        }
      } else if (!fresh.gone.has(l.remoteId)) {
        unknown.add(l.remoteId);
      }
    });

    const device: Map<number, contact.Contact> = await this.contacts.readAll();
    const deviceEntries: DeviceEntry[] = [];
    device.forEach((c: contact.Contact, id: number) => {
      deviceEntries.push({ id: id, data: fromDevice(c) });
    });
    const googleEntries: GoogleEntry[] = [];
    google.forEach((p: GPerson, name: string) => {
      googleEntries.push({ remoteId: name, data: fromPerson(p) });
    });
    return {
      plan: makePlan(links, deviceEntries, googleEntries, unknown, contactRules(mode)),
      device: device,
      google: google,
      firstSync: links.length === 0
    };
  }

  /**
   * Carries out a plan. One failing contact does not stop the others, and each
   * link is saved right after its contact, so an interrupted run can resume.
   */
  async apply(sync: PreparedContacts, progress: Progress): Promise<SyncOutcome> {
    const plan: SyncPlan = sync.plan;
    const runner: StepRunner = new StepRunner(stepCount(plan), progress);
    const written: Link[] = [];

    plan.dropLinks.forEach((l: Link) => {
      this.store.removeLink(KIND_CONTACTS, l.remoteId);
    });

    try {
      for (const op of plan.updates) {
        await runner.step(() => this.applyUpdate(op, sync, written));
      }
      for (const entry of plan.createOnGoogle) {
        await runner.step(async () => {
          const created: GPerson = await this.people.create(toPerson(entry.data, filledFields(entry.data), {}));
          this.store.saveLink(KIND_CONTACTS, {
            remoteId: created.resourceName as string,
            localId: entry.id,
            deviceBase: entry.data,
            googleBase: fromPerson(created),
            staleEtag: ''
          });
        });
      }
      for (const entry of plan.createOnDevice) {
        await runner.step(async () => {
          const id: number = await this.contacts.create(entry.data, filledFields(entry.data));
          if (id <= 0) {
            throw new Error(tr('error_contact_rejected'));
          }
          const link: Link = {
            remoteId: entry.remoteId,
            localId: id,
            deviceBase: entry.data,
            googleBase: entry.data,
            staleEtag: ''
          };
          this.store.saveLink(KIND_CONTACTS, link);
          written.push(link);
        });
      }
      for (const op of plan.deleteOnGoogle) {
        await runner.step(() => this.deleteOnGoogle(op));
      }
      for (const op of plan.deleteOnDevice) {
        await runner.step(async () => {
          await this.contacts.remove(sync.device.get(op.link.localId) as contact.Contact);
          this.store.removeLink(KIND_CONTACTS, op.link.remoteId);
        });
      }
    } finally {
      await this.rememberStoredState(written);
    }
    if (runner.outcome.failed === 0) {
      this.store.set(LAST_CONTACT_SYNC, Date.now().toString());
    }
    return runner.outcome;
  }

  private async applyUpdate(op: UpdateOp, sync: PreparedContacts, written: Link[]): Promise<void> {
    const link: Link = {
      remoteId: op.link.remoteId,
      localId: op.link.localId,
      deviceBase: op.device.data,
      googleBase: op.google.data,
      staleEtag: op.link.staleEtag
    };
    if (op.merged.googleChanges.length > 0) {
      const original: GPerson = sync.google.get(link.remoteId) as GPerson;
      const body: GPerson = toPerson(op.merged.google, op.merged.googleChanges, original);
      const updated: GPerson = await this.people.update(body, updateMask(op.merged.googleChanges));
      link.googleBase = fromPerson(updated);
      link.staleEtag = original.etag ?? '';
    }
    if (op.merged.deviceChanges.length > 0) {
      const original: contact.Contact = sync.device.get(link.localId) as contact.Contact;
      await this.contacts.update(op.merged.device, op.merged.deviceChanges, original);
      link.deviceBase = op.merged.device;
      written.push(link);
    }
    // Saved only after both writes: a half-done merge is then simply redone.
    this.store.saveLink(KIND_CONTACTS, link);
  }

  private async deleteOnGoogle(op: DeleteOp): Promise<void> {
    await this.people.remove(op.link.remoteId);
    this.store.markDeleted(op.link.remoteId);
    this.store.removeLink(KIND_CONTACTS, op.link.remoteId);
  }

  /**
   * The phone may store a value slightly differently from what was written.
   * Reading it back keeps that from looking like a user edit next time.
   */
  private async rememberStoredState(written: Link[]): Promise<void> {
    if (written.length === 0) {
      return;
    }
    const device: Map<number, contact.Contact> = await this.contacts.readAll();
    written.forEach((l: Link) => {
      const c: contact.Contact | undefined = device.get(l.localId);
      if (c) {
        l.deviceBase = fromDevice(c) as SyncData;
        this.store.saveLink(KIND_CONTACTS, l);
      }
    });
  }
}
