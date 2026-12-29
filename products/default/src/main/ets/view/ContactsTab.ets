import { AppServices, exclusive, KEY_BUSY, KEY_READY, KEY_VERSION, modeLabel } from '../AppServices';
import { MODE_OFF } from '../model/SyncData';
import { ContactSync, LAST_CONTACT_SYNC, PreparedContacts } from '../sync/ContactSync';
import { addToSummary, countChanges, emptySummary, PlanSummary } from '../sync/Planner';
import { SyncOutcome } from '../sync/StepRunner';
import { ReviewCard } from './ReviewCard';
import { CARD, sectionTitle } from './Styles';
import { SyncStatus } from './SyncStatus';
import { tr } from '../util/Strings';

@Component
export struct ContactsTab {
  @StorageProp(KEY_READY) ready: boolean = false;
  @StorageProp(KEY_BUSY) busy: boolean = false;
  @StorageProp(KEY_VERSION) @Watch('refresh') version: number = 0;
  @State mode: string = MODE_OFF;
  @State allowed: boolean = false;
  @State lastSync: string = '';
  @State message: string = '';
  @State isError: boolean = false;
  @State done: number = 0;
  @State total: number = 0;
  @State summary: PlanSummary | undefined = undefined;
  private pending?: PreparedContacts;

  aboutToAppear(): void {
    this.refresh();
  }

  refresh(): void {
    if (!this.ready) {
      return;
    }
    const s: AppServices = AppServices.get();
    this.mode = s.contactsMode();
    this.allowed = s.canSyncContacts();
    this.lastSync = s.lastSync(LAST_CONTACT_SYNC);
  }

  private async report(run: Promise<string>): Promise<void> {
    const error: string = await run;
    this.total = 0;
    if (error !== '') {
      this.isError = true;
      this.message = error;
    }
  }

  private sync(): void {
    this.isError = false;
    this.message = '';
    this.report(exclusive(async () => {
      const s: AppServices = AppServices.get();
      if (!(await s.contacts.requestAccess())) {
        throw new Error(tr('contacts_access_needed'));
      }
      this.message = tr('comparing_contacts');
      const prepared: PreparedContacts = await s.contactSync.prepare(this.mode);
      const deletions: number = prepared.plan.deleteOnDevice.length + prepared.plan.deleteOnGoogle.length;
      if (countChanges(prepared.plan) > 0 && (prepared.firstSync || deletions > 0)) {
        const summary: PlanSummary = emptySummary();
        addToSummary(summary, prepared.plan);
        this.pending = prepared;
        this.summary = summary;
        this.message = '';
        return;
      }
      await this.apply(prepared);
    }));
  }

  private confirm(): void {
    const prepared: PreparedContacts | undefined = this.pending;
    this.pending = undefined;
    this.summary = undefined;
    if (prepared) {
      this.report(exclusive(() => this.apply(prepared)));
    }
  }

  private async apply(prepared: PreparedContacts): Promise<void> {
    const changes: number = countChanges(prepared.plan);
    this.message = tr('syncing');
    const engine: ContactSync = AppServices.get().contactSync;
    const outcome: SyncOutcome = await engine.apply(prepared, (done: number, total: number) => {
      this.done = done;
      this.total = total;
    });
    if (outcome.failed > 0) {
      this.isError = true;
      this.message = tr('contacts_failed', outcome.failed, outcome.firstError);
    } else {
      this.message = changes === 0 ? tr('up_to_date') : tr('done_changes', changes);
    }
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 8 }) {
          sectionTitle($r('app.string.tab_contacts'))
          Text(modeLabel(this.mode)).fontSize(18).fontWeight(FontWeight.Medium)
          Text(this.lastSync === '' ? $r('app.string.not_synced') : $r('app.string.last_synced', this.lastSync))
            .fontSize(14).fontColor($r('sys.color.font_secondary'))
        }
        .attributeModifier(CARD)

        if (!this.allowed) {
          Text($r('app.string.contacts_not_allowed')).fontSize(16).width('100%')
        } else if (this.mode === MODE_OFF) {
          Text($r('app.string.sync_off')).fontSize(16).width('100%')
        } else if (this.summary) {
          ReviewCard({
            summary: this.summary,
            onApply: () => this.confirm(),
            onCancel: () => {
              this.pending = undefined;
              this.summary = undefined;
            }
          })
        } else {
          Button($r('app.string.sync_now')).width('100%')
            .enabled(this.ready && !this.busy)
            .onClick(() => this.sync())
        }
        SyncStatus({
          busy: this.busy,
          done: this.done,
          total: this.total,
          message: this.message,
          isError: this.isError
        })
      }
      .padding(16)
      .constraintSize({ maxWidth: 600 })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }
}
