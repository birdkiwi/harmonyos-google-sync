import { abilityAccessCtrl, common, PermissionRequestResult, Permissions } from '@kit.AbilityKit';
import { contact } from '@kit.ContactsKit';
import { SyncData } from '../model/SyncData';
import { toAttributes, toDevice } from './DeviceMapper';

const PERMISSIONS: Permissions[] = ['ohos.permission.READ_CONTACTS', 'ohos.permission.WRITE_CONTACTS'];

export class DeviceContacts {
  private readonly context: common.UIAbilityContext;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async requestAccess(): Promise<boolean> {
    const manager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const answer: PermissionRequestResult = await manager.requestPermissionsFromUser(this.context, PERMISSIONS);
    if (answer.authResults.every((r: number) => r === 0)) {
      return true;
    }
    // The dialog is shown only once; after a refusal the settings sheet is needed.
    const shown: boolean = (answer.dialogShownResults ?? []).some((s: boolean) => s);
    if (shown || answer.authResults.includes(2)) {
      return false;
    }
    const settings: abilityAccessCtrl.GrantStatus[] =
      await manager.requestPermissionOnSetting(this.context, PERMISSIONS);
    return settings.every((s: abilityAccessCtrl.GrantStatus) => s === 0);
  }

  async readAll(): Promise<Map<number, contact.Contact>> {
    const result: Map<number, contact.Contact> = new Map();
    const all: contact.Contact[] = await contact.queryContacts(this.context);
    all.forEach((c: contact.Contact) => {
      if (c.id !== undefined && c.id > 0) {
        result.set(c.id, c);
      }
    });
    return result;
  }

  create(data: SyncData, fields: string[]): Promise<number> {
    return contact.addContact(this.context, toDevice(data, fields, {}));
  }

  update(data: SyncData, fields: string[], original: contact.Contact): Promise<void> {
    return contact.updateContact(this.context, toDevice(data, fields, original), toAttributes(fields));
  }

  remove(original: contact.Contact): Promise<void> {
    return contact.deleteContact(this.context, original.key ?? '');
  }
}
