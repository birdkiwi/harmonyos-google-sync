import { AppServices, exclusive, KEY_BUSY, KEY_READY, KEY_VERSION, modeLabel } from '../AppServices';
import { MODE_OFF } from '../model/SyncData';
import { CalendarSync, LAST_CALENDAR_SYNC, PreparedCalendar, PreparedSet, SelectedCalendar, stepCount }
  from '../sync/CalendarSync';
import { addToSummary, emptySummary, PlanSummary, summaryTotal } from '../sync/Planner';
import { StepRunner } from '../sync/StepRunner';
import { ReviewCard } from './ReviewCard';
import { CARD, sectionTitle } from './Styles';
import { SyncStatus } from './SyncStatus';
import { tr } from '../util/Strings';

@Component
export struct CalendarTab {
  @StorageProp(KEY_READY) ready: boolean = false;
  @StorageProp(KEY_BUSY) busy: boolean = false;
  @StorageProp(KEY_VERSION) @Watch('refresh') version: number = 0;
  @State mode: string = MODE_OFF;
  @State allowed: boolean = false;
  @State calendars: SelectedCalendar[] = [];
  @State lastSync: string = '';
  @State message: string = '';
  @State isError: boolean = false;
  @State done: number = 0;
  @State total: number = 0;
  @State summary: PlanSummary | undefined = undefined;
  private pending: PreparedCalendar[] = [];
  onOpenSettings: () => void = () => {};

  aboutToAppear(): void {
    this.refresh();
  }

  refresh(): void {
    if (!this.ready) {
      return;
    }
    const s: AppServices = AppServices.get();
    this.mode = s.calendarMode();
    this.allowed = s.canSyncCalendar();
    this.calendars = s.selectedCalendars();
    this.lastSync = s.lastSync(LAST_CALENDAR_SYNC);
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
      if (!(await s.calendars.requestAccess())) {
        throw new Error(tr('calendar_access_needed'));
      }
      const prepared: PreparedCalendar[] = [];
      for (const c of this.calendars) {
        this.message = tr('comparing_calendar', c.name);
        const p: PreparedCalendar | undefined = await s.calendarSync.prepare(c, this.mode);
        if (p) {
          prepared.push(p);
        }
      }
      const summary: PlanSummary = emptySummary();
      let firstSync: boolean = false;
      prepared.forEach((p: PreparedCalendar) => {
        p.sets.forEach((set: PreparedSet) => {
          addToSummary(summary, set.plan);
          firstSync = firstSync || s.store.links(set.kind).length === 0;
        });
      });
      const deletions: number = summary.deleteDevice.length + summary.deleteGoogle.length;
      if (summaryTotal(summary) > 0 && (firstSync || deletions > 0)) {
        this.pending = prepared;
        this.summary = summary;
        this.message = '';
        return;
      }
      await this.apply(prepared, summaryTotal(summary));
    }));
  }

  private confirm(): void {
    const prepared: PreparedCalendar[] = this.pending;
    const changes: number = this.summary ? summaryTotal(this.summary) : 0;
    this.pending = [];
    this.summary = undefined;
    this.report(exclusive(() => this.apply(prepared, changes)));
  }

  private async apply(prepared: PreparedCalendar[], changes: number): Promise<void> {
    this.message = tr('syncing');
    const engine: CalendarSync = AppServices.get().calendarSync;
    const runner: StepRunner = new StepRunner(stepCount(prepared), (done: number, total: number) => {
      this.done = done;
      this.total = total;
    });
    for (const p of prepared) {
      await engine.apply(p, runner);
    }
    if (runner.outcome.failed > 0) {
      this.isError = true;
      this.message = tr('events_failed', runner.outcome.failed, runner.outcome.firstError);
    } else {
      AppServices.get().store.set(LAST_CALENDAR_SYNC, Date.now().toString());
      this.message = changes === 0 ? tr('up_to_date') : tr('done_changes', changes);
    }
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 8 }) {
          sectionTitle($r('app.string.tab_calendar'))
          Text(modeLabel(this.mode)).fontSize(18).fontWeight(FontWeight.Medium)
          Text(this.lastSync === '' ? $r('app.string.not_synced') : $r('app.string.last_synced', this.lastSync))
            .fontSize(14).fontColor($r('sys.color.font_secondary'))
          ForEach(this.calendars, (c: SelectedCalendar) => {
            Row({ space: 8 }) {
              Circle().width(10).height(10).fill(c.color || '#4285F4')
              Text(c.name).fontSize(16).layoutWeight(1)
              if (c.readOnly) {
                Text($r('app.string.read_only')).fontSize(12).fontColor($r('sys.color.font_secondary'))
              }
            }
            .width('100%')
          }, (c: SelectedCalendar) => c.id)
        }
        .attributeModifier(CARD)

        if (!this.allowed) {
          Text($r('app.string.calendar_not_allowed')).fontSize(16).width('100%')
          Button($r('app.string.open_settings'), { buttonStyle: ButtonStyleMode.NORMAL })
            .onClick(() => this.onOpenSettings())
        } else if (this.mode === MODE_OFF) {
          Text($r('app.string.sync_off')).fontSize(16).width('100%')
        } else if (this.calendars.length === 0) {
          Text($r('app.string.no_calendars')).fontSize(16).width('100%')
          Button($r('app.string.open_settings'), { buttonStyle: ButtonStyleMode.NORMAL })
            .onClick(() => this.onOpenSettings())
        } else if (this.summary) {
          ReviewCard({
            summary: this.summary,
            onApply: () => this.confirm(),
            onCancel: () => {
              this.pending = [];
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
