<p align="center">
  <img src="docs/logo.png" width="160" alt="Synchronizer logo: a crocodile holding sync arrows">
</p>

# Synchronizer

**English** · [Русский](README.ru.md) · [简体中文](README.zh-CN.md) · [Español](README.es.md)

Syncs Google Contacts and Google Calendar with the HarmonyOS contacts and calendar (API 26).

<p align="center">
  <img src="docs/screenshots/contacts.png" width="240" alt="Contacts tab">
  <img src="docs/screenshots/calendar.png" width="240" alt="Calendar tab">
  <img src="docs/screenshots/settings.png" width="240" alt="Settings tab">
</p>

## Setup

### 1. Google Cloud

1. Create a project at https://console.cloud.google.com and enable the **People API** and the **Google Calendar API**.
2. Configure the OAuth consent screen: user type *External*, scopes `openid`, `email`,
   `https://www.googleapis.com/auth/contacts` and `https://www.googleapis.com/auth/calendar`. Add your account as a test user.
3. Create an OAuth client ID of type **iOS** with this app's bundle name as the bundle ID. Google has no
   HarmonyOS type; the iOS one allows a custom-scheme redirect and needs no client secret.
4. Replace `YOUR_CLIENT_ID` with the part before `.apps.googleusercontent.com` in **both**
   - `products/default/src/main/ets/config/GoogleConfig.ets`
   - `products/default/src/main/module.json5` (the redirect scheme)

While the consent screen is in *Testing*, Google expires the sign-in after 7 days.

#### Your own client, without rebuilding

People can also use their own Google client from the installed app: **Settings → Advanced settings**. They
create a client ID of type **Desktop app** (not iOS) in their own project, enable the APIs as in steps 1–2, then
enter the client ID (with or without `.apps.googleusercontent.com`) and the client secret. The client can only
be changed while signed out, because Google ties the sign-in to the client that issued it. Step-by-step
instructions for end users are in the app: **Advanced settings → How to get a client ID and secret**
(`pages/ClientHelp.ets`, texts `client_help_*` in `scripts/strings.py`).

An iOS client could only send the browser back to `com.googleusercontent.apps.<prefix>`. The app receives only
the one scheme in `module.json5`, so a different client could not return to it. A Desktop app client returns to
`http://127.0.0.1:<port>` instead: during sign-in the app listens on a free local port (`google/Loopback.ets`),
asks the system to delay suspending it, and then shows a page with a button that opens the app again.

### 2. Huawei signing

`READ_CONTACTS` and `WRITE_CONTACTS` are restricted (`system_basic`) permissions. The calendar permissions
(`READ_CALENDAR`, `WRITE_CALENDAR`) are normal ones and need no approval. Choose your bundle name in
`AppScope/app.json5`, request both permissions in AppGallery Connect, and sign with a profile that includes them.
Without that the app will not install.

The repository's `build-profile.json5` has no signing config. In DevEco Studio, open **File → Project Structure →
Signing Configs** and sign in (or choose your own certificate and profile); DevEco adds the config locally.

## How sync behaves

Settings has a direction for contacts and for calendars: two-way, Google → this device only, this device → Google only,
or off.

- Two-way: edits to different fields are combined. If both sides changed the same value, Google wins.
  A record deleted on one side is deleted on the other, unless it was edited there; then it is restored.
- One-way: only changes on the source side are copied, and they always win. Records deleted on the target
  stay deleted; records that exist only on the target are left alone.
- The first sync and every sync that deletes something show a summary and wait for confirmation.
- Sync runs when you press the button, with the app open. There is no background sync.

### Contacts
- Synced: name, nickname, note, company, job title, birthday, phones, emails, addresses, websites.
- Not synced, and left as they are: photos, groups/labels, birthdays without a year, other dates, IM, relations.

### Calendars
- Each chosen Google calendar gets its own calendar on the phone, named "<name> (Google)". Only events in
  those calendars are synced; the phone's other calendars are not touched.
- Synced: title, time, time zone, all-day, location, description, reminders, repeat rules and skipped dates.
  Guests and the meeting link are copied to the phone only. No invitation emails are ever sent.
- Events that ended more than 90 days ago are left alone.
- Copied to the phone but never changed on Google: events in calendars you cannot edit, events organized by
  someone else, special events (out of office, birthdays, ...), and repeating events whose rule the phone cannot
  represent, such as "last Friday of the month". Those are copied as single occurrences for the next year.
- A changed occurrence of a repeating event is a separate event on the phone.

## Code (`products/default/src/main/ets`)

| Path | Purpose |
| --- | --- |
| `model/`, `sync/Merge.ets`, `sync/Planner.ets` | Matching, merging and sync modes; no system APIs |
| `calendar/` | Event conversion, repeat rules, time zones |
| `sync/ContactSync.ets`, `sync/CalendarSync.ets` | Read both sides, apply the plan |
| `google/` | Sign-in, People API, Calendar API |
| `device/` | Permissions, phone contacts and calendars |
| `store/` | Encrypted database with pairings and settings |
| `view/`, `pages/` | Tabs: Contacts, Calendar, Settings |

Unit tests are in `products/default/src/test`. `hvigorw test` needs DevEco's previewer; to run them in plain
Node instead: `node scripts/run-unit-tests.cjs`.

## Languages

The app is in English, Russian, Simplified Chinese and Spanish, and follows the device language
(English for any other). All texts live in one table in `scripts/strings.py`. To change or add
a text, edit the table and run `python3 scripts/strings.py`: it writes every
`resources/<language>/element/string.json` and checks that each language has every text and
the same `%s` and `%d` placeholders. Don't edit those JSON files by hand.

## License

[MIT](LICENSE)
