import { contact } from '@kit.ContactsKit';
import { clean, findItem, Item, SyncData } from '../model/SyncData';
import {
  decodeName, emptyContact, encodeName, F_ADDRESSES, F_BIRTHDAY, F_COMPANY, F_EMAILS, F_NAME, F_NICKNAME, F_NOTE,
  F_PHONES, F_TITLE, F_WEBSITES, NameParts
} from '../model/ContactData';

const CUSTOM: number = 0;
// Index = label id in the contact API, value = Google type. 0 is "custom".
const PHONE_LABELS: string[] = ['', 'home', 'mobile', 'work', 'workFax', 'homeFax', 'pager', 'other', 'callback', 'car',
  'companyMain', 'isdn', 'main', 'otherFax', 'radio', 'telex', 'ttyTdd', 'workMobile', 'workPager', 'assistant', 'mms'];
// Shared by emails and postal addresses.
const PLACE_LABELS: string[] = ['', 'home', 'work', 'other'];
const EVENT_BIRTHDAY: number = 3;

function readLabel(table: string[], id: number | undefined, name: string | undefined): string {
  if (id !== undefined && id > CUSTOM && id < table.length) {
    return table[id];
  }
  return clean(name);
}

interface DeviceLabel {
  id: number;
  name?: string;
}

function writeLabel(table: string[], label: string): DeviceLabel {
  if (label === '') {
    return { id: table.indexOf('other') };
  }
  const id: number = table.indexOf(label);
  return id > CUSTOM ? { id: id } : { id: CUSTOM, name: label };
}

function readDate(text: string): string {
  const m: RegExpMatchArray | null = text.trim().match(/^(\d{4})[-\/.]?(\d{1,2})[-\/.]?(\d{1,2})(?!\d)/);
  return m ? `${m[1]}-${m[2].padStart(2, '0')}-${m[3].padStart(2, '0')}` : '';
}

function isBirthday(e: contact.Event): boolean {
  return e.labelId === EVENT_BIRTHDAY;
}

export function fromDevice(c: contact.Contact): SyncData {
  const data: SyncData = emptyContact();
  if (c.name) {
    data.scalars[F_NAME] = encodeName({
      prefix: clean(c.name.namePrefix),
      given: clean(c.name.givenName),
      middle: clean(c.name.middleName),
      family: clean(c.name.familyName),
      suffix: clean(c.name.nameSuffix),
      full: clean(c.name.fullName)
    });
  }
  data.scalars[F_NICKNAME] = clean(c.nickName?.nickName);
  data.scalars[F_NOTE] = clean(c.note?.noteContent);
  data.scalars[F_COMPANY] = clean(c.organization?.name);
  data.scalars[F_TITLE] = clean(c.organization?.title);
  const birthday: contact.Event | undefined = (c.events ?? []).find((e: contact.Event) => isBirthday(e));
  data.scalars[F_BIRTHDAY] = birthday ? readDate(birthday.eventDate) : '';

  data.lists[F_PHONES] = (c.phoneNumbers ?? []).map((p: contact.PhoneNumber): Item => {
    return { value: clean(p.phoneNumber), label: readLabel(PHONE_LABELS, p.labelId, p.labelName) };
  }).filter((i: Item) => i.value !== '');
  data.lists[F_EMAILS] = (c.emails ?? []).map((e: contact.Email): Item => {
    return { value: clean(e.email), label: readLabel(PLACE_LABELS, e.labelId, e.labelName) };
  }).filter((i: Item) => i.value !== '');
  data.lists[F_WEBSITES] = (c.websites ?? []).map((w: contact.Website): Item => {
    return { value: clean(w.website), label: '' };
  }).filter((i: Item) => i.value !== '');
  data.lists[F_ADDRESSES] = (c.postalAddresses ?? []).map((a: contact.PostalAddress): Item => {
    return {
      value: clean(a.postalAddress),
      label: readLabel(PLACE_LABELS, a.labelId, a.labelName),
      address: {
        street: clean(a.street),
        city: clean(a.city),
        region: clean(a.region),
        postcode: clean(a.postcode),
        country: clean(a.country),
        neighborhood: clean(a.neighborhood),
        pobox: clean(a.pobox)
      }
    };
  }).filter((i: Item) => i.value !== '');
  return data;
}

function buildEvents(birthday: string, original: contact.Event[]): contact.Event[] {
  const others: contact.Event[] = original.filter((e: contact.Event) => !isBirthday(e));
  if (birthday === '') {
    return others;
  }
  const event: contact.Event = { eventDate: birthday, labelId: EVENT_BIRTHDAY };
  return others.concat([event]);
}

function buildName(encoded: string, old: contact.Name | undefined): contact.Name {
  const n: NameParts = decodeName(encoded);
  return {
    fullName: n.full,
    givenName: n.given,
    middleName: n.middle,
    familyName: n.family,
    namePrefix: n.prefix,
    nameSuffix: n.suffix,
    givenNamePhonetic: old?.givenNamePhonetic,
    middleNamePhonetic: old?.middleNamePhonetic,
    familyNamePhonetic: old?.familyNamePhonetic
  };
}

/**
 * Builds the phone contact with `fields` taken from `data`. Everything else
 * (photo, groups, anniversaries, IM, ...) is carried over from `original`.
 */
export function toDevice(data: SyncData, fields: string[], original: contact.Contact): contact.Contact {
  const has = (f: string): boolean => fields.includes(f);
  const result: contact.Contact = {
    id: original.id,
    key: original.key,
    name: original.name,
    nickName: original.nickName,
    note: original.note,
    organization: original.organization,
    events: original.events,
    phoneNumbers: original.phoneNumbers,
    emails: original.emails,
    postalAddresses: original.postalAddresses,
    websites: original.websites,
    groups: original.groups,
    imAddresses: original.imAddresses,
    relations: original.relations,
    sipAddresses: original.sipAddresses,
    portrait: original.portrait
  };
  if (has(F_NAME)) {
    result.name = buildName(data.scalars[F_NAME], original.name);
  }
  if (has(F_NICKNAME)) {
    result.nickName = { nickName: data.scalars[F_NICKNAME] };
  }
  if (has(F_NOTE)) {
    result.note = { noteContent: data.scalars[F_NOTE] };
  }
  if (has(F_COMPANY) || has(F_TITLE)) {
    result.organization = { name: data.scalars[F_COMPANY], title: data.scalars[F_TITLE] };
  }
  if (has(F_BIRTHDAY)) {
    result.events = buildEvents(data.scalars[F_BIRTHDAY], original.events ?? []);
  }
  if (has(F_PHONES)) {
    result.phoneNumbers = data.lists[F_PHONES].map((i: Item): contact.PhoneNumber => {
      const l: DeviceLabel = writeLabel(PHONE_LABELS, i.label);
      return { phoneNumber: i.value, labelId: l.id, labelName: l.name };
    });
  }
  if (has(F_EMAILS)) {
    result.emails = data.lists[F_EMAILS].map((i: Item): contact.Email => {
      const l: DeviceLabel = writeLabel(PLACE_LABELS, i.label);
      const old: contact.Email | undefined = (original.emails ?? [])
        .find((e: contact.Email) => findItem(F_EMAILS, [i], e.email) !== undefined);
      return { email: i.value, labelId: l.id, labelName: l.name, displayName: old?.displayName };
    });
  }
  if (has(F_WEBSITES)) {
    result.websites = data.lists[F_WEBSITES].map((i: Item): contact.Website => {
      return { website: i.value };
    });
  }
  if (has(F_ADDRESSES)) {
    result.postalAddresses = data.lists[F_ADDRESSES].map((i: Item): contact.PostalAddress => {
      const l: DeviceLabel = writeLabel(PLACE_LABELS, i.label);
      return {
        postalAddress: i.value,
        labelId: l.id,
        labelName: l.name,
        street: i.address?.street,
        city: i.address?.city,
        region: i.address?.region,
        postcode: i.address?.postcode,
        country: i.address?.country,
        neighborhood: i.address?.neighborhood,
        pobox: i.address?.pobox
      };
    });
  }
  return result;
}

export function toAttributes(fields: string[]): contact.ContactAttributes {
  const attributes: Set<contact.Attribute> = new Set();
  fields.forEach((f: string) => {
    if (f === F_NAME) {
      attributes.add(contact.Attribute.ATTR_NAME);
    } else if (f === F_NICKNAME) {
      attributes.add(contact.Attribute.ATTR_NICKNAME);
    } else if (f === F_NOTE) {
      attributes.add(contact.Attribute.ATTR_NOTE);
    } else if (f === F_COMPANY || f === F_TITLE) {
      attributes.add(contact.Attribute.ATTR_ORGANIZATION);
    } else if (f === F_BIRTHDAY) {
      attributes.add(contact.Attribute.ATTR_CONTACT_EVENT);
    } else if (f === F_PHONES) {
      attributes.add(contact.Attribute.ATTR_PHONE);
    } else if (f === F_EMAILS) {
      attributes.add(contact.Attribute.ATTR_EMAIL);
    } else if (f === F_ADDRESSES) {
      attributes.add(contact.Attribute.ATTR_POSTAL_ADDRESS);
    } else if (f === F_WEBSITES) {
      attributes.add(contact.Attribute.ATTR_WEBSITE);
    }
  });
  return { attributes: Array.from(attributes) };
}
