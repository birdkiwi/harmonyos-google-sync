/** The subset of People API resources this app reads and writes. */
export interface GSource {
  type?: string;
  id?: string;
  etag?: string;
}

export interface GMetadata {
  sources?: GSource[];
}

export interface GName {
  displayName?: string;
  unstructuredName?: string;
  givenName?: string;
  middleName?: string;
  familyName?: string;
  honorificPrefix?: string;
  honorificSuffix?: string;
  phoneticGivenName?: string;
  phoneticMiddleName?: string;
  phoneticFamilyName?: string;
}

export interface GValue {
  value?: string;
  type?: string;
}

export interface GBiography {
  value?: string;
  contentType?: string;
}

export interface GOrganization {
  name?: string;
  title?: string;
}

export interface GAddress {
  formattedValue?: string;
  type?: string;
  streetAddress?: string;
  city?: string;
  region?: string;
  postalCode?: string;
  country?: string;
  extendedAddress?: string;
  poBox?: string;
}

export interface GDate {
  year?: number;
  month?: number;
  day?: number;
}

export interface GBirthday {
  date?: GDate;
}

export interface GPerson {
  resourceName?: string;
  etag?: string;
  metadata?: GMetadata;
  names?: GName[];
  nicknames?: GValue[];
  biographies?: GBiography[];
  organizations?: GOrganization[];
  birthdays?: GBirthday[];
  phoneNumbers?: GValue[];
  emailAddresses?: GValue[];
  addresses?: GAddress[];
  urls?: GValue[];
}

export interface GStatus {
  code?: number;
}

export interface GPersonResponse {
  person?: GPerson;
  requestedResourceName?: string;
  httpStatusCode?: number;
  status?: GStatus;
}

export interface GListResponse {
  connections?: GPerson[];
  nextPageToken?: string;
}

export interface GBatchGetResponse {
  responses?: GPersonResponse[];
}
