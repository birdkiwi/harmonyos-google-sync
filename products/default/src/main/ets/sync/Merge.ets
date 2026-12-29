import {
  copyData, FieldSet, findItem, Item, itemKey, MODE_TO_DEVICE, MODE_TO_GOOGLE, MODE_TWO_WAY, sameValue, SyncData
} from '../model/SyncData';

export interface MergeResult {
  device: SyncData;
  google: SyncData;
  /** Fields that have to be written to each side. */
  deviceChanges: string[];
  googleChanges: string[];
}

/** Packed names compare by their words, so "Ivanov Ivan" equals "ivan ivanov". */
function looseKey(field: string, value: string): string {
  if (field !== 'name') {
    return value;
  }
  const full: string = value.split('\u001f').pop() ?? '';
  return full.toLowerCase().split(/[\s,]+/).filter((s: string) => s !== '').sort().join(' ');
}

function unchanged(field: string, a: Item, b: Item): boolean {
  return sameValue(field, a, b) && a.label === b.label;
}

/** Across sides a missing label means "unknown", not "different". */
function equivalent(field: string, a: Item, b: Item): boolean {
  return sameValue(field, a, b) && (a.label === b.label || a.label === '' || b.label === '');
}

/**
 * Replays what happened to `src` since the last sync onto `dst` (in place).
 * Entries only `dst` knows about are kept. Returns whether `dst` was altered.
 */
function replay(field: string, srcBase: Item[], src: Item[], dstBase: Item[], dst: Item[], srcWins: boolean,
  oneWay: boolean): boolean {
  let altered: boolean = false;
  const dstOriginal: Item[] = dst.slice();

  srcBase.forEach((b: Item) => {
    if (findItem(field, src, b.value)) {
      return;
    }
    const target: Item | undefined = findItem(field, dst, b.value);
    const targetBase: Item | undefined = findItem(field, dstBase, b.value);
    // Removed here but edited there: the edit survives, unless only this side counts.
    if (target && (oneWay || (targetBase && unchanged(field, target, targetBase)))) {
      dst.splice(dst.indexOf(target), 1);
      altered = true;
    }
  });

  src.forEach((s: Item) => {
    const base: Item | undefined = findItem(field, srcBase, s.value);
    if (base && unchanged(field, base, s)) {
      return;
    }
    const target: Item | undefined = findItem(field, dstOriginal, s.value);
    if (!target) {
      if (!dst.some((i: Item) => itemKey(field, i.value) === itemKey(field, s.value))) {
        dst.push(s);
        altered = true;
      }
      return;
    }
    if (equivalent(field, target, s)) {
      return;
    }
    const targetBase: Item | undefined = findItem(field, dstBase, s.value);
    const targetEdited: boolean = !targetBase || !unchanged(field, targetBase, target);
    const at: number = dst.indexOf(target);
    if (at >= 0 && (srcWins || !targetEdited)) {
      const label: string = s.label !== '' ? s.label : target.label;
      dst[at] = { value: s.value, label: label, address: s.address };
      altered = true;
    }
  });
  return altered;
}

/**
 * Three-way merge. Each side is compared with its *own* last-synced state, so
 * anything one platform cannot store exactly is not mistaken for a user edit.
 *
 * Two-way: edits to different fields or entries are combined. If both sides
 * edited the same value Google wins, except that an edit beats a removal.
 * One-way: only edits on the source side are copied, and they always win.
 * Edits on the other side are neither copied nor undone.
 */
export function merge(fields: FieldSet, mode: string, deviceBase: SyncData, device: SyncData, googleBase: SyncData,
  google: SyncData): MergeResult {
  const result: MergeResult = {
    device: copyData(device),
    google: copyData(google),
    deviceChanges: [],
    googleChanges: []
  };
  const toGoogle: boolean = mode === MODE_TWO_WAY || mode === MODE_TO_GOOGLE;
  const toDevice: boolean = mode === MODE_TWO_WAY || mode === MODE_TO_DEVICE;

  fields.scalars.forEach((f: string) => {
    const d: string = device.scalars[f];
    const g: string = google.scalars[f];
    const deviceEdited: boolean = d !== deviceBase.scalars[f];
    const googleEdited: boolean = g !== googleBase.scalars[f];
    if (d === g) {
      return;
    }
    let takeDevice: boolean = false;
    let takeGoogle: boolean = false;
    if (mode === MODE_TWO_WAY) {
      if (deviceEdited && googleEdited && looseKey(f, d) === looseKey(f, g)) {
        return;
      }
      takeDevice = deviceEdited && (!googleEdited || g === '');
      takeGoogle = googleEdited && !takeDevice;
    } else {
      takeDevice = toGoogle && deviceEdited;
      takeGoogle = toDevice && googleEdited;
    }
    if (takeDevice) {
      result.google.scalars[f] = d;
      result.googleChanges.push(f);
    } else if (takeGoogle) {
      result.device.scalars[f] = g;
      result.deviceChanges.push(f);
    }
  });

  fields.lists.forEach((f: string) => {
    if (toGoogle && replay(f, deviceBase.lists[f], device.lists[f], googleBase.lists[f], result.google.lists[f],
      mode === MODE_TO_GOOGLE, mode === MODE_TO_GOOGLE)) {
      result.googleChanges.push(f);
    }
    if (toDevice && replay(f, googleBase.lists[f], google.lists[f], deviceBase.lists[f], result.device.lists[f],
      true, mode === MODE_TO_DEVICE)) {
      result.deviceChanges.push(f);
    }
  });
  return result;
}
