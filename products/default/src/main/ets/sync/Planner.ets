import { emptyData, FieldSet, MODE_TO_DEVICE, MODE_TO_GOOGLE, MODE_TWO_WAY, SyncData } from '../model/SyncData';
import { merge, MergeResult } from './Merge';

/** Remembers which phone record belongs to which Google record. */
export interface Link {
  /** Google id: a contact resource name or a calendar event reference. */
  remoteId: string;
  /** Phone id: a contact id or a calendar event id. */
  localId: number;
  deviceBase: SyncData;
  googleBase: SyncData;
  /** Google etag before our last write; seeing it again means a stale read. */
  staleEtag: string;
}

export interface DeviceEntry {
  id: number;
  data: SyncData;
}

export interface GoogleEntry {
  remoteId: string;
  data: SyncData;
}

export interface UpdateOp {
  link: Link;
  device: DeviceEntry;
  google: GoogleEntry;
  merged: MergeResult;
}

export interface DeleteOp {
  link: Link;
  name: string;
}

export interface SyncPlan {
  updates: UpdateOp[];
  createOnGoogle: DeviceEntry[];
  createOnDevice: GoogleEntry[];
  deleteOnGoogle: DeleteOp[];
  deleteOnDevice: DeleteOp[];
  /** Links whose records are gone or are about to be recreated. */
  dropLinks: Link[];
}

/** What differs between contacts and calendar events. */
export interface PlanRules {
  fields: FieldSet;
  mode: string;
  /** Lookup keys for pairing records that have no link yet, strongest first. */
  keys: (data: SyncData) => string[];
  isSame: (a: SyncData, b: SyncData) => boolean;
  /** Records with nothing worth copying. */
  isBlank: (data: SyncData) => boolean;
  title: (data: SyncData) => string;
}

/** Finds and claims the not-yet-used Google entry for the same record. */
class Matcher {
  private readonly index: Map<string, GoogleEntry[]> = new Map();
  private readonly used: Set<string> = new Set();
  private readonly rules: PlanRules;

  constructor(entries: GoogleEntry[], rules: PlanRules) {
    this.rules = rules;
    entries.forEach((g: GoogleEntry) => {
      rules.keys(g.data).forEach((k: string) => {
        const list: GoogleEntry[] | undefined = this.index.get(k);
        if (list) {
          list.push(g);
        } else {
          this.index.set(k, [g]);
        }
      });
    });
  }

  claim(data: SyncData): GoogleEntry | undefined {
    const keys: string[] = this.rules.keys(data);
    for (let i = 0; i < keys.length; i++) {
      const hit: GoogleEntry | undefined = (this.index.get(keys[i]) ?? [])
        .find((g: GoogleEntry) => !this.used.has(g.remoteId) && this.rules.isSame(data, g.data));
      if (hit) {
        this.used.add(hit.remoteId);
        return hit;
      }
    }
    return undefined;
  }

  isUsed(remoteId: string): boolean {
    return this.used.has(remoteId);
  }
}

function isUntouched(fields: FieldSet, base: SyncData, current: SyncData): boolean {
  return merge(fields, MODE_TWO_WAY, base, current, base, base).googleChanges.length === 0;
}

/**
 * Compares both sides with the saved links and decides what to do. Pure:
 * nothing is written. `unknown` holds Google ids whose state could not be
 * read (or that are deliberately left alone); their links are untouched.
 *
 * In one-way modes the source decides: its additions, edits and deletions are
 * copied. A record deleted on the target stays deleted, and records that exist
 * only on the target are left alone.
 */
export function makePlan(links: Link[], device: DeviceEntry[], google: GoogleEntry[], unknown: Set<string>,
  rules: PlanRules): SyncPlan {
  const plan: SyncPlan = {
    updates: [],
    createOnGoogle: [],
    createOnDevice: [],
    deleteOnGoogle: [],
    deleteOnDevice: [],
    dropLinks: []
  };
  const mode: string = rules.mode;
  const deviceById: Map<number, DeviceEntry> = new Map();
  device.forEach((d: DeviceEntry) => {
    deviceById.set(d.id, d);
  });
  const googleById: Map<string, GoogleEntry> = new Map();
  google.forEach((g: GoogleEntry) => {
    googleById.set(g.remoteId, g);
  });

  const linkedDevice: Set<number> = new Set();
  const linkedGoogle: Set<string> = new Set();
  const orphans: Map<string, Link> = new Map();
  const update = (link: Link, d: DeviceEntry, g: GoogleEntry): void => {
    plan.updates.push({
      link: link,
      device: d,
      google: g,
      merged: merge(rules.fields, mode, link.deviceBase, d.data, link.googleBase, g.data)
    });
  };

  links.forEach((link: Link) => {
    const d: DeviceEntry | undefined = deviceById.get(link.localId);
    const g: GoogleEntry | undefined = googleById.get(link.remoteId);
    if (unknown.has(link.remoteId)) {
      linkedDevice.add(link.localId);
      return;
    }
    if (d && g) {
      linkedDevice.add(d.id);
      linkedGoogle.add(g.remoteId);
      update(link, d, g);
    } else if (d) {
      // Gone from Google.
      linkedDevice.add(d.id);
      if (mode === MODE_TO_DEVICE || (mode === MODE_TWO_WAY && isUntouched(rules.fields, link.deviceBase, d.data))) {
        plan.deleteOnDevice.push({ link: link, name: rules.title(d.data) });
      } else if (mode === MODE_TWO_WAY) {
        // Edited on the phone after Google deleted it: the edit wins, recreate.
        linkedDevice.delete(d.id);
        plan.dropLinks.push(link);
      }
    } else if (g) {
      orphans.set(g.remoteId, link);
    } else {
      plan.dropLinks.push(link);
    }
  });

  // Orphaned Google records take part in matching: after a phone restore the
  // same records come back with new ids and must not be seen as deletions.
  const matcher: Matcher = new Matcher(google.filter((g: GoogleEntry) => !linkedGoogle.has(g.remoteId)), rules);
  device.filter((d: DeviceEntry) => !linkedDevice.has(d.id) && !rules.isBlank(d.data)).forEach((d: DeviceEntry) => {
    const g: GoogleEntry | undefined = matcher.claim(d.data);
    if (!g) {
      if (mode !== MODE_TO_DEVICE) {
        plan.createOnGoogle.push(d);
      }
      return;
    }
    const old: Link | undefined = orphans.get(g.remoteId);
    const link: Link = {
      remoteId: g.remoteId,
      localId: d.id,
      deviceBase: old ? old.deviceBase : emptyData(rules.fields),
      googleBase: old ? old.googleBase : emptyData(rules.fields),
      staleEtag: old ? old.staleEtag : ''
    };
    update(link, d, g);
  });

  google.forEach((g: GoogleEntry) => {
    if (linkedGoogle.has(g.remoteId) || matcher.isUsed(g.remoteId)) {
      return;
    }
    const link: Link | undefined = orphans.get(g.remoteId);
    if (link) {
      // Gone from the phone.
      if (mode === MODE_TO_GOOGLE || (mode === MODE_TWO_WAY && isUntouched(rules.fields, link.googleBase, g.data))) {
        plan.deleteOnGoogle.push({ link: link, name: rules.title(g.data) });
        return;
      }
      if (mode === MODE_TO_DEVICE) {
        // Deleted on the phone on purpose; keep the link so it stays deleted.
        return;
      }
      plan.dropLinks.push(link);
    }
    if (mode !== MODE_TO_GOOGLE && !rules.isBlank(g.data)) {
      plan.createOnDevice.push(g);
    }
  });
  return plan;
}

export function countChanges(plan: SyncPlan): number {
  return plan.createOnDevice.length + plan.createOnGoogle.length + plan.deleteOnDevice.length +
    plan.deleteOnGoogle.length + plan.updates.filter((u: UpdateOp) => u.merged.deviceChanges.length > 0).length +
    plan.updates.filter((u: UpdateOp) => u.merged.googleChanges.length > 0).length;
}

/** Totals over one or more plans, for the review screen. */
export interface PlanSummary {
  addDevice: number;
  updateDevice: number;
  addGoogle: number;
  updateGoogle: number;
  deleteDevice: string[];
  deleteGoogle: string[];
}

export function emptySummary(): PlanSummary {
  return { addDevice: 0, updateDevice: 0, addGoogle: 0, updateGoogle: 0, deleteDevice: [], deleteGoogle: [] };
}

export function addToSummary(summary: PlanSummary, plan: SyncPlan): void {
  summary.addDevice += plan.createOnDevice.length;
  summary.addGoogle += plan.createOnGoogle.length;
  summary.updateDevice += plan.updates.filter((u: UpdateOp) => u.merged.deviceChanges.length > 0).length;
  summary.updateGoogle += plan.updates.filter((u: UpdateOp) => u.merged.googleChanges.length > 0).length;
  plan.deleteOnDevice.forEach((d: DeleteOp) => {
    summary.deleteDevice.push(d.name);
  });
  plan.deleteOnGoogle.forEach((d: DeleteOp) => {
    summary.deleteGoogle.push(d.name);
  });
}

export function summaryTotal(s: PlanSummary): number {
  return s.addDevice + s.updateDevice + s.addGoogle + s.updateGoogle + s.deleteDevice.length + s.deleteGoogle.length;
}
