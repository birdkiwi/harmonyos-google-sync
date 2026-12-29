import { clean, findItem, Item, itemKey, SyncData } from '../model/SyncData';
import {
  CONTACT_FIELDS, decodeName, emptyContact, encodeName, F_ADDRESSES, F_BIRTHDAY, F_COMPANY, F_EMAILS, F_NAME,
  F_NICKNAME, F_NOTE, F_PHONES, F_TITLE, F_WEBSITES, NameParts, partsMatchFull
} from '../model/ContactData';
import { GAddress, GBiography, GDate, GName, GOrganization, GPerson, GValue } from './GoogleTypes';

export const PERSON_FIELDS: string =
  'names,nicknames,biographies,organizations,birthdays,phoneNumbers,emailAddresses,addresses,urls,metadata';

const FIELD_TO_GOOGLE: Record<string, string> = {
  'name': 'names',
  'nickname': 'nicknames',
  'note': 'biographies',
  'company': 'organizations',
  'title': 'organizations',
  'birthday': 'birthdays',
  'phones': 'phoneNumbers',
  'emails': 'emailAddresses',
  'addresses': 'addresses',
  'websites': 'urls'
};

function pad(n: number, width: number): string {
  return n.toString().padStart(width, '0');
}

function toItems(values: GValue[] | undefined): Item[] {
  return (values ?? []).filter((v: GValue) => clean(v.value) !== '')
    .map((v: GValue): Item => {
      return { value: clean(v.value), label: clean(v.type) };
    });
}

function addressText(a: GAddress): string {
  if (clean(a.formattedValue) !== '') {
    return clean(a.formattedValue);
  }
  return [a.streetAddress, a.extendedAddress, a.city, a.region, a.postalCode, a.country]
    .map((s: string | undefined) => clean(s)).filter((s: string) => s !== '').join(', ');
}

export function fromPerson(p: GPerson): SyncData {
  const data: SyncData = emptyContact();
  if (p.names && p.names.length > 0) {
    const n: GName = p.names[0];
    data.scalars[F_NAME] = encodeName({
      prefix: clean(n.honorificPrefix),
      given: clean(n.givenName),
      middle: clean(n.middleName),
      family: clean(n.familyName),
      suffix: clean(n.honorificSuffix),
      full: clean(n.displayName) || clean(n.unstructuredName)
    });
  }
  if (p.nicknames && p.nicknames.length > 0) {
    data.scalars[F_NICKNAME] = clean(p.nicknames[0].value);
  }
  if (p.biographies && p.biographies.length > 0) {
    data.scalars[F_NOTE] = clean(p.biographies[0].value);
  }
  if (p.organizations && p.organizations.length > 0) {
    data.scalars[F_COMPANY] = clean(p.organizations[0].name);
    data.scalars[F_TITLE] = clean(p.organizations[0].title);
  }
  if (p.birthdays && p.birthdays.length > 0) {
    // Birthdays without a year have no equivalent on the phone; they stay on Google only.
    const d: GDate | undefined = p.birthdays[0].date;
    if (d && d.year && d.month && d.day) {
      data.scalars[F_BIRTHDAY] = `${pad(d.year, 4)}-${pad(d.month, 2)}-${pad(d.day, 2)}`;
    }
  }
  data.lists[F_PHONES] = toItems(p.phoneNumbers);
  data.lists[F_EMAILS] = toItems(p.emailAddresses);
  data.lists[F_WEBSITES] = toItems(p.urls);
  data.lists[F_ADDRESSES] = (p.addresses ?? []).filter((a: GAddress) => addressText(a) !== '')
    .map((a: GAddress): Item => {
      return {
        value: addressText(a),
        label: clean(a.type),
        address: {
          street: clean(a.streetAddress),
          city: clean(a.city),
          region: clean(a.region),
          postcode: clean(a.postalCode),
          country: clean(a.country),
          neighborhood: clean(a.extendedAddress),
          pobox: clean(a.poBox)
        }
      };
    });
  return data;
}

function optional(value: string): string | undefined {
  return value === '' ? undefined : value;
}

/** Keeps Google's own entry when it is unchanged, so its extra details survive. */
function buildValues(field: string, items: Item[], original: GValue[] | undefined): GValue[] {
  const before: GValue[] = original ?? [];
  return items.map((i: Item): GValue => {
    const old: GValue | undefined = before.find((v: GValue) => clean(v.value) === i.value && clean(v.type) === i.label) ??
      before.find((v: GValue) => itemKey(field, clean(v.value)) === itemKey(field, i.value));
    if (old) {
      old.value = i.value;
      old.type = optional(i.label);
      return old;
    }
    return { value: i.value, type: optional(i.label) };
  });
}

function buildAddresses(items: Item[], original: GAddress[] | undefined): GAddress[] {
  const before: Item[] = (original ?? []).map((a: GAddress): Item => {
    return { value: addressText(a), label: '' };
  });
  return items.map((i: Item): GAddress => {
    const match: Item | undefined = findItem(F_ADDRESSES, before, i.value);
    if (match && original) {
      const old: GAddress = original[before.indexOf(match)];
      old.type = optional(i.label);
      return old;
    }
    return {
      formattedValue: i.value,
      type: optional(i.label),
      streetAddress: optional(i.address?.street ?? ''),
      city: optional(i.address?.city ?? ''),
      region: optional(i.address?.region ?? ''),
      postalCode: optional(i.address?.postcode ?? ''),
      country: optional(i.address?.country ?? ''),
      extendedAddress: optional(i.address?.neighborhood ?? ''),
      poBox: optional(i.address?.pobox ?? '')
    };
  });
}

function buildNames(encoded: string, original: GName[] | undefined): GName[] {
  if (encoded === '') {
    return [];
  }
  const old: GName = original && original.length > 0 ? original[0] : {};
  const n: NameParts = decodeName(encoded);
  const name: GName = {
    phoneticGivenName: old.phoneticGivenName,
    phoneticMiddleName: old.phoneticMiddleName,
    phoneticFamilyName: old.phoneticFamilyName
  };
  if (partsMatchFull(n)) {
    name.givenName = optional(n.given);
    name.middleName = optional(n.middle);
    name.familyName = optional(n.family);
    name.honorificPrefix = optional(n.prefix);
    name.honorificSuffix = optional(n.suffix);
  } else {
    name.unstructuredName = n.full;
  }
  return [name];
}

function buildOrganizations(data: SyncData, original: GOrganization[] | undefined): GOrganization[] {
  const all: GOrganization[] = (original ?? []).slice();
  const company: string = data.scalars[F_COMPANY];
  const title: string = data.scalars[F_TITLE];
  if (company === '' && title === '') {
    return all.slice(1);
  }
  if (all.length === 0) {
    all.push({});
  }
  all[0].name = optional(company);
  all[0].title = optional(title);
  return all;
}

function buildBirthday(value: string): GDate {
  const p: string[] = value.split('-');
  return { year: Number(p[0]), month: Number(p[1]), day: Number(p[2]) };
}

/**
 * Builds the body for a create or update that contains only `fields`.
 * Google replaces each listed field as a whole, so `original` must be the
 * latest person: whatever this app does not understand is carried over from it.
 */
export function toPerson(data: SyncData, fields: string[], original: GPerson): GPerson {
  const p: GPerson = {
    resourceName: original.resourceName,
    etag: original.etag,
    metadata: original.metadata
  };
  fields.forEach((f: string) => {
    if (f === F_NAME) {
      p.names = buildNames(data.scalars[f], original.names);
    } else if (f === F_NICKNAME) {
      const rest: GValue[] = (original.nicknames ?? []).slice(1);
      p.nicknames = data.scalars[f] === '' ? rest : [{ value: data.scalars[f] } as GValue].concat(rest);
    } else if (f === F_NOTE) {
      const note: GBiography = { value: data.scalars[f], contentType: 'TEXT_PLAIN' };
      p.biographies = data.scalars[f] === '' ? [] : [note];
    } else if (f === F_COMPANY || f === F_TITLE) {
      p.organizations = buildOrganizations(data, original.organizations);
    } else if (f === F_BIRTHDAY) {
      p.birthdays = data.scalars[f] === '' ? [] : [{ date: buildBirthday(data.scalars[f]) }];
    } else if (f === F_PHONES) {
      p.phoneNumbers = buildValues(f, data.lists[f], original.phoneNumbers);
    } else if (f === F_EMAILS) {
      p.emailAddresses = buildValues(f, data.lists[f], original.emailAddresses);
    } else if (f === F_WEBSITES) {
      p.urls = buildValues(f, data.lists[f], original.urls);
    } else if (f === F_ADDRESSES) {
      p.addresses = buildAddresses(data.lists[f], original.addresses);
    }
  });
  return p;
}

/** Update mask for the changed fields, without duplicates. */
export function updateMask(fields: string[]): string {
  return Array.from(new Set(fields.map((f: string) => FIELD_TO_GOOGLE[f]))).join(',');
}

export function filledFields(data: SyncData): string[] {
  return CONTACT_FIELDS.scalars.filter((f: string) => data.scalars[f] !== '')
    .concat(CONTACT_FIELDS.lists.filter((f: string) => data.lists[f].length > 0));
}
