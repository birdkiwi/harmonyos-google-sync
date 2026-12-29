import { emptyData, FieldSet, Item, itemKey, SyncData } from './SyncData';

/** Contact fields on top of the generic record in SyncData.ets. */
export interface NameParts {
  prefix: string;
  given: string;
  middle: string;
  family: string;
  suffix: string;
  full: string;
}

export const F_NAME: string = 'name';
export const F_NICKNAME: string = 'nickname';
export const F_NOTE: string = 'note';
export const F_COMPANY: string = 'company';
export const F_TITLE: string = 'title';
export const F_BIRTHDAY: string = 'birthday';
export const F_PHONES: string = 'phones';
export const F_EMAILS: string = 'emails';
export const F_ADDRESSES: string = 'addresses';
export const F_WEBSITES: string = 'websites';

export const CONTACT_FIELDS: FieldSet = {
  scalars: [F_NAME, F_NICKNAME, F_NOTE, F_COMPANY, F_TITLE, F_BIRTHDAY],
  lists: [F_PHONES, F_EMAILS, F_ADDRESSES, F_WEBSITES]
};

const NAME_SEPARATOR: string = '\u001f';

/** A name changes as one unit, so its parts are packed into one scalar. */
export function encodeName(n: NameParts): string {
  const structured: string = [n.prefix, n.given, n.middle, n.family, n.suffix].filter((s: string) => s !== '').join(' ');
  const full: string = n.full !== '' ? n.full : structured;
  if (full === '') {
    return '';
  }
  return [n.prefix, n.given, n.middle, n.family, n.suffix, full].join(NAME_SEPARATOR);
}

export function decodeName(encoded: string): NameParts {
  const p: string[] = encoded.split(NAME_SEPARATOR);
  const at = (i: number): string => i < p.length ? p[i] : '';
  return { prefix: at(0), given: at(1), middle: at(2), family: at(3), suffix: at(4), full: at(5) };
}

/** Case- and order-insensitive, so "Ivanov Ivan" equals "ivan ivanov". */
export function textKey(text: string): string {
  return text.toLowerCase().split(/[\s,]+/).filter((s: string) => s !== '').sort().join(' ');
}

export function nameKey(data: SyncData): string {
  return textKey(decodeName(data.scalars[F_NAME]).full);
}

/** True when given/family/... spell out the same words as the full name. */
export function partsMatchFull(n: NameParts): boolean {
  const joined: string = [n.prefix, n.given, n.middle, n.family, n.suffix].join(' ');
  return textKey(joined) !== '' && textKey(joined) === textKey(n.full);
}

/** Identity of a list entry: entries with equal keys are the same phone/email/... */
/** Nothing that identifies a person; such records are never copied across. */
export function isBlank(data: SyncData): boolean {
  return data.scalars[F_NAME] === '' && data.scalars[F_COMPANY] === '' && data.scalars[F_NICKNAME] === '' &&
    data.lists[F_PHONES].length === 0 && data.lists[F_EMAILS].length === 0;
}

export function reachKeys(data: SyncData): string[] {
  const keys: string[] = [];
  data.lists[F_PHONES].forEach((i: Item) => {
    keys.push('p:' + itemKey(F_PHONES, i.value));
  });
  data.lists[F_EMAILS].forEach((i: Item) => {
    keys.push('e:' + itemKey(F_EMAILS, i.value));
  });
  return keys;
}

/** Whether two records describe the same person well enough to link them. */
export function isSamePerson(a: SyncData, b: SyncData): boolean {
  const aName: string = nameKey(a);
  const bName: string = nameKey(b);
  const aKeys: string[] = reachKeys(a);
  const bKeys: string[] = reachKeys(b);
  const shared: boolean = aKeys.some((k: string) => bKeys.includes(k));
  if (aName !== '' && bName !== '') {
    // A shared landline with different names is a family, not a duplicate.
    return aName === bName && (shared || aKeys.length === 0 || bKeys.length === 0);
  }
  if (aName === '' && bName === '' && !shared) {
    return a.scalars[F_COMPANY] !== '' && a.scalars[F_COMPANY] === b.scalars[F_COMPANY] &&
      aKeys.length === 0 && bKeys.length === 0;
  }
  return shared;
}

export function emptyContact(): SyncData {
  return emptyData(CONTACT_FIELDS);
}

/** Display name for summaries. */
export function contactTitle(data: SyncData): string {
  const full: string = decodeName(data.scalars[F_NAME]).full;
  if (full !== '') {
    return full;
  }
  const first = (f: string): string => data.lists[f].length > 0 ? data.lists[f][0].value : '';
  return data.scalars[F_COMPANY] || first(F_PHONES) || first(F_EMAILS) || '?';
}

/** Matching keys: phone numbers and emails first, the name last. */
export function contactKeys(data: SyncData): string[] {
  return reachKeys(data).concat(['n:' + nameKey(data)]);
}
