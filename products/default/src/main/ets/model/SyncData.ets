/**
 * Platform-neutral record. Contacts and calendar events from the phone and
 * from Google are all converted to this shape, so merging and planning never
 * need to know about any API.
 */
export interface AddressParts {
  street: string;
  city: string;
  region: string;
  postcode: string;
  country: string;
  neighborhood: string;
  pobox: string;
}

export interface Item {
  value: string;
  /** Google-style type ("home", "mobile", ...) or free text for custom labels. */
  label: string;
  address?: AddressParts;
}

export interface SyncData {
  scalars: Record<string, string>;
  lists: Record<string, Item[]>;
}

/** Which fields a kind of record has. */
export interface FieldSet {
  scalars: string[];
  lists: string[];
}

export const MODE_TWO_WAY: string = 'two-way';
export const MODE_TO_DEVICE: string = 'to-device';
export const MODE_TO_GOOGLE: string = 'to-google';
export const MODE_OFF: string = 'off';

export function emptyData(fields: FieldSet): SyncData {
  const scalars: Record<string, string> = {};
  const lists: Record<string, Item[]> = {};
  fields.scalars.forEach((f: string) => {
    scalars[f] = '';
  });
  fields.lists.forEach((f: string) => {
    lists[f] = [];
  });
  return { scalars: scalars, lists: lists };
}

export function copyData(data: SyncData): SyncData {
  return JSON.parse(JSON.stringify(data)) as SyncData;
}

export function clean(value: string | undefined | null): string {
  return value ? value.replace(/\r\n/g, '\n').trim() : '';
}

function compactPhone(value: string): string {
  return value.replace(/[^0-9+*#,;]/g, '');
}

/** Identity of a list entry: entries with equal keys are the same phone/email/... */
export function itemKey(field: string, value: string): string {
  if (field === 'phones') {
    const compact: string = compactPhone(value);
    // Service codes and numbers with extensions are only equal when identical.
    if (/[*#,;]/.test(compact)) {
      return compact;
    }
    const digits: string = compact.replace(/\D/g, '');
    if (digits === '') {
      return value.trim().toLowerCase();
    }
    // "+7 916 123-45-67" and "8 916 123-45-67" are the same number.
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }
  if (field === 'websites') {
    return value.trim().toLowerCase().replace(/^https?:\/\//, '').replace(/\/$/, '');
  }
  return value.toLowerCase().replace(/[\s,]+/g, ' ').trim();
}

export function sameValue(field: string, a: Item, b: Item): boolean {
  if (field === 'phones') {
    return compactPhone(a.value) === compactPhone(b.value);
  }
  return a.value.trim() === b.value.trim();
}

export function findItem(field: string, items: Item[], value: string): Item | undefined {
  const key: string = itemKey(field, value);
  return items.find((i: Item) => itemKey(field, i.value) === key);
}
