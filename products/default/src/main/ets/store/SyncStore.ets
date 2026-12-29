import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { SyncData } from '../model/SyncData';
import { Link } from '../sync/Planner';

export const KIND_CONTACTS: string = 'contacts';

/**
 * Encrypted local database: links between phone and Google records (one set
 * per kind, e.g. contacts or one calendar), recently deleted ids and settings.
 */
export class SyncStore {
  private readonly db: relationalStore.RdbStore;

  private constructor(db: relationalStore.RdbStore) {
    this.db = db;
  }

  static async open(context: common.Context): Promise<SyncStore> {
    const db: relationalStore.RdbStore = await relationalStore.getRdbStore(context, {
      name: 'sync.db',
      securityLevel: relationalStore.SecurityLevel.S3,
      encrypt: true
    });
    db.executeSync('CREATE TABLE IF NOT EXISTS links (kind TEXT NOT NULL, remote TEXT NOT NULL, ' +
      'local_id INTEGER NOT NULL, device_base TEXT NOT NULL, google_base TEXT NOT NULL, stale_etag TEXT NOT NULL, ' +
      'PRIMARY KEY (kind, remote))');
    db.executeSync('CREATE TABLE IF NOT EXISTS deleted (resource TEXT PRIMARY KEY, time INTEGER NOT NULL)');
    db.executeSync('CREATE TABLE IF NOT EXISTS setting (name TEXT PRIMARY KEY, value TEXT NOT NULL)');
    // Version 1 kept contact links in their own table.
    const old: relationalStore.ResultSet =
      db.querySqlSync("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'link'");
    const hasOld: boolean = old.goToNextRow();
    old.close();
    if (hasOld) {
      db.executeSync(`INSERT OR IGNORE INTO links SELECT '${KIND_CONTACTS}', resource, contact_id, device_base, ` +
        'google_base, stale_etag FROM link');
      db.executeSync('DROP TABLE link');
    }
    return new SyncStore(db);
  }

  links(kind: string): Link[] {
    const rows: relationalStore.ResultSet = this.db.querySqlSync(
      'SELECT remote, local_id, device_base, google_base, stale_etag FROM links WHERE kind = ?', [kind]);
    const result: Link[] = [];
    try {
      while (rows.goToNextRow()) {
        result.push({
          remoteId: rows.getString(0),
          localId: rows.getLong(1),
          deviceBase: JSON.parse(rows.getString(2)) as SyncData,
          googleBase: JSON.parse(rows.getString(3)) as SyncData,
          staleEtag: rows.getString(4)
        });
      }
    } finally {
      rows.close();
    }
    return result;
  }

  saveLink(kind: string, link: Link): void {
    this.db.executeSync('INSERT OR REPLACE INTO links VALUES (?, ?, ?, ?, ?, ?)', [kind, link.remoteId, link.localId,
      JSON.stringify(link.deviceBase), JSON.stringify(link.googleBase), link.staleEtag]);
  }

  removeLink(kind: string, remoteId: string): void {
    this.db.executeSync('DELETE FROM links WHERE kind = ? AND remote = ?', [kind, remoteId]);
  }

  /** Forgets the pairings of one kind. Records themselves are not touched. */
  clearLinks(kind: string): void {
    this.db.executeSync('DELETE FROM links WHERE kind = ?', [kind]);
  }

  markDeleted(resourceName: string): void {
    this.db.executeSync('INSERT OR REPLACE INTO deleted VALUES (?, ?)', [resourceName, Date.now()]);
  }

  /** Contacts we deleted recently; Google may keep listing them for a while. */
  recentlyDeleted(maxAgeMs: number): Set<string> {
    this.db.executeSync('DELETE FROM deleted WHERE time < ?', [Date.now() - maxAgeMs]);
    const rows: relationalStore.ResultSet = this.db.querySqlSync('SELECT resource FROM deleted');
    const result: Set<string> = new Set();
    try {
      while (rows.goToNextRow()) {
        result.add(rows.getString(0));
      }
    } finally {
      rows.close();
    }
    return result;
  }

  get(name: string): string {
    const rows: relationalStore.ResultSet = this.db.querySqlSync('SELECT value FROM setting WHERE name = ?', [name]);
    try {
      return rows.goToNextRow() ? rows.getString(0) : '';
    } finally {
      rows.close();
    }
  }

  set(name: string, value: string): void {
    this.db.executeSync('INSERT OR REPLACE INTO setting VALUES (?, ?)', [name, value]);
  }

  /** Everything tied to a Google account: all links and sync times. */
  forgetAccount(): void {
    this.db.executeSync('DELETE FROM links');
    this.db.executeSync('DELETE FROM deleted');
    this.db.executeSync("DELETE FROM setting WHERE name LIKE 'lastSync%' OR name = 'calendars'");
  }
}
