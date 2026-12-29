/** The subset of Google Calendar API v3 resources this app uses. */
export interface GReminder {
  method?: string;
  minutes?: number;
}

export interface GReminders {
  useDefault?: boolean;
  overrides?: GReminder[];
}

export interface GCalendarEntry {
  id: string;
  summary?: string;
  summaryOverride?: string;
  backgroundColor?: string;
  accessRole?: string;
  primary?: boolean;
  timeZone?: string;
  defaultReminders?: GReminder[];
}

export interface GCalendarList {
  items?: GCalendarEntry[];
  nextPageToken?: string;
}

export interface GEventTime {
  date?: string;
  dateTime?: string;
  timeZone?: string;
}

export interface GAttendee {
  email?: string;
  displayName?: string;
  organizer?: boolean;
  resource?: boolean;
  responseStatus?: string;
}

export interface GOrganizer {
  email?: string;
  self?: boolean;
}

export interface GEntryPoint {
  entryPointType?: string;
  uri?: string;
}

export interface GConference {
  entryPoints?: GEntryPoint[];
}

export interface GEvent {
  id?: string;
  etag?: string;
  status?: string;
  eventType?: string;
  summary?: string;
  description?: string;
  location?: string;
  start?: GEventTime;
  end?: GEventTime;
  recurrence?: string[];
  recurringEventId?: string;
  originalStartTime?: GEventTime;
  reminders?: GReminders;
  attendees?: GAttendee[];
  organizer?: GOrganizer;
  hangoutLink?: string;
  conferenceData?: GConference;
}

export interface GEventList {
  items?: GEvent[];
  nextPageToken?: string;
}
