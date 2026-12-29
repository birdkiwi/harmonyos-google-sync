/**
 * The part of your Google OAuth client ID before ".apps.googleusercontent.com".
 * See README.md. The same value must appear in the redirect scheme in
 * module.json5 (abilities > skills > uris).
 */
export const GOOGLE_CLIENT_PREFIX: string = '358551528748-djlg0vpcj994omeomeqjbstt0nr333qj';

export const CLIENT_ID_SUFFIX: string = '.apps.googleusercontent.com';
export const GOOGLE_CLIENT_ID: string = `${GOOGLE_CLIENT_PREFIX}${CLIENT_ID_SUFFIX}`;
export const REDIRECT_SCHEME: string = `com.googleusercontent.apps.${GOOGLE_CLIENT_PREFIX}`;
export const REDIRECT_URI: string = `${REDIRECT_SCHEME}:/oauth2redirect`;
/** Brings the app to the front from the browser without carrying a sign-in result. */
export const RETURN_URI: string = `${REDIRECT_SCHEME}:/return`;
export const CONTACTS_SCOPE: string = 'https://www.googleapis.com/auth/contacts';
/** Full access is needed to list calendars as well as to edit their events. */
export const CALENDAR_SCOPE: string = 'https://www.googleapis.com/auth/calendar';

export function isConfigured(): boolean {
  return GOOGLE_CLIENT_PREFIX !== 'YOUR_CLIENT_ID';
}

/** The OAuth client used for sign-in: the built-in one, or one set under Advanced settings. */
export interface OAuthClient {
  id: string;
  /** Empty for the built-in iOS client; Desktop app clients need one. */
  secret: string;
  /** A Desktop app client: Google returns to a loopback address instead of the app's own scheme. */
  custom: boolean;
}

export const BUILT_IN_CLIENT: OAuthClient = { id: GOOGLE_CLIENT_ID, secret: '', custom: false };

/** Accepts "123-abc" or "123-abc.apps.googleusercontent.com"; returns the prefix, or '' if invalid. */
export function clientPrefix(input: string): string {
  let text: string = input.trim();
  if (text.endsWith(CLIENT_ID_SUFFIX)) {
    text = text.substring(0, text.length - CLIENT_ID_SUFFIX.length);
  }
  return /^[0-9]+-[A-Za-z0-9_]+$/.test(text) ? text : '';
}
