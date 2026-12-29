import { common } from '@kit.AbilityKit';
import { AppServices, exclusive, KEY_BUSY, KEY_READY, KEY_VERSION, modeLabels, MODES } from '../AppServices';
import { tr } from '../util/Strings';
import { GCalendarEntry } from '../google/CalendarTypes';
import { linkKind, SelectedCalendar, toSelected } from '../sync/CalendarSync';
import { CARD, sectionTitle } from './Styles';
import { applyLanguage, LANGUAGE_NAMES, LANGUAGES, savedLanguage } from '../util/Language';

/** Below this content width (vp) labels and pickers are stacked, as on phones. */
const NARROW_WIDTH: number = 480;

@Component
export struct SettingsTab {
  @StorageProp(KEY_READY) ready: boolean = false;
  @StorageProp(KEY_BUSY) busy: boolean = false;
  @StorageProp(KEY_VERSION) @Watch('refresh') version: number = 0;
  @State signedIn: boolean = false;
  @State email: string = '';
  @State contactsAllowed: boolean = false;
  @State calendarAllowed: boolean = false;
  @State contactsMode: string = '';
  @State calendarMode: string = '';
  @State selected: SelectedCalendar[] = [];
  @State available: SelectedCalendar[] = [];
  @State message: string = '';
  @State language: string = 'default';
  @State advancedOpen: boolean = false;
  /** Phone-width layout: pickers go below their labels. */
  @State narrow: boolean = true;
  @State customClient: boolean = false;
  @State clientIdInput: string = '';
  @State clientSecretInput: string = '';

  aboutToAppear(): void {
    this.language = savedLanguage(this.getUIContext().getHostContext() as common.Context);
    this.refresh();
  }

  refresh(): void {
    if (!this.ready) {
      return;
    }
    const s: AppServices = AppServices.get();
    this.signedIn = s.auth.isSignedIn();
    this.email = s.auth.email();
    this.contactsAllowed = s.canSyncContacts();
    this.calendarAllowed = s.canSyncCalendar();
    this.contactsMode = s.contactsMode();
    this.calendarMode = s.calendarMode();
    this.selected = s.selectedCalendars();
    this.customClient = s.auth.client().custom;
    if (!this.signedIn) {
      this.available = [];
    }
  }

  private async report(run: Promise<string>): Promise<void> {
    this.message = await run;
  }

  private signIn(): void {
    this.report(exclusive(async () => {
      await AppServices.get().auth.startSignIn(this.getUIContext().getHostContext() as common.UIAbilityContext);
    }));
  }

  private signOut(): void {
    this.report(exclusive(() => AppServices.get().auth.signOut()));
  }

  private loadCalendars(): void {
    this.report(exclusive(async () => {
      const list: GCalendarEntry[] = await AppServices.get().calendarApi.listCalendars();
      this.available = list.filter((c: GCalendarEntry) => c.accessRole !== 'freeBusyReader')
        .map((c: GCalendarEntry) => toSelected(c))
        .sort((a: SelectedCalendar, b: SelectedCalendar) => a.name.localeCompare(b.name));
    }));
  }

  private isSelected(id: string): boolean {
    return this.selected.some((c: SelectedCalendar) => c.id === id);
  }

  private toggle(c: SelectedCalendar, on: boolean): void {
    const s: AppServices = AppServices.get();
    if (on) {
      s.setSelectedCalendars(this.selected.filter((x: SelectedCalendar) => x.id !== c.id).concat([c]));
      return;
    }
    this.getUIContext().showAlertDialog({
      title: tr('stop_syncing_title', c.name),
      message: tr('stop_syncing_message'),
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => this.refresh()
      },
      secondaryButton: {
        value: $r('app.string.stop_syncing'),
        fontColor: $r('sys.color.warning'),
        action: () => {
          this.report(exclusive(async () => {
            s.setSelectedCalendars(this.selected.filter((x: SelectedCalendar) => x.id !== c.id));
            if (await s.calendars.requestAccess()) {
              await s.calendars.remove(c.id);
            }
            s.store.clearLinks(linkKind(c.id, false));
            s.store.clearLinks(linkKind(c.id, true));
          }));
        }
      }
    });
  }

  @Builder
  modePicker(label: ResourceStr, mode: string, onChange: (mode: string) => void, enabled: boolean) {
    // Choices like "Google → this device only" leave no room for the label beside them on a phone.
    Flex({
      direction: this.narrow ? FlexDirection.Column : FlexDirection.Row,
      alignItems: this.narrow ? ItemAlign.Start : ItemAlign.Center
    }) {
      Text(label).fontSize(16).flexGrow(this.narrow ? 0 : 1).margin({ bottom: this.narrow ? 8 : 0 })
      Select(modeLabels().map((l: string): SelectOption => {
        return { value: l };
      }))
        .selected(Math.max(0, MODES.indexOf(mode)))
        .value(modeLabels()[Math.max(0, MODES.indexOf(mode))])
        .enabled(enabled && !this.busy)
        .onSelect((index: number) => onChange(MODES[index]))
    }
    .width('100%')
  }

  languageNames(): string[] {
    return LANGUAGE_NAMES.map((n: string, i: number) => i === 0 ? tr('language_system') : n);
  }

  @Builder
  languagePicker() {
    Row() {
      Text($r('app.string.language')).fontSize(16).layoutWeight(1)
      Select(this.languageNames().map((l: string): SelectOption => {
        return { value: l };
      }))
        .selected(Math.max(0, LANGUAGES.indexOf(this.language)))
        .value(this.languageNames()[Math.max(0, LANGUAGES.indexOf(this.language))])
        .enabled(!this.busy)
        .onSelect((index: number) => this.changeLanguage(LANGUAGES[index]))
    }
    .width('100%')
  }

  changeLanguage(language: string): void {
    if (language === this.language) {
      return;
    }
    try {
      this.language = language;
      applyLanguage(this.getUIContext().getHostContext() as common.UIAbilityContext, language);
    } catch (e) {
      this.message = (e as Error).message || tr('error_generic');
    }
  }

  private toggleAdvanced(): void {
    this.advancedOpen = !this.advancedOpen;
    if (this.advancedOpen && this.ready) {
      // Loaded on opening only, so a settings refresh never overwrites what is being typed.
      this.clientIdInput = AppServices.get().auth.customClientPrefix();
      this.clientSecretInput = AppServices.get().auth.customClientSecret();
    }
  }

  private saveClient(id: string, secret: string): void {
    try {
      AppServices.get().auth.setCustomClient(id, secret);
      this.clientIdInput = AppServices.get().auth.customClientPrefix();
      this.clientSecretInput = AppServices.get().auth.customClientSecret();
      this.message = '';
      AppServices.changed();
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.custom_client_saved') });
    } catch (e) {
      this.message = (e as Error).message || tr('error_generic');
    }
  }

  @Builder
  advancedSection() {
    Column({ space: 12 }) {
      Row() {
        Text($r('app.string.advanced_section')).fontSize(14).fontColor($r('sys.color.font_secondary'))
          .layoutWeight(1)
        SymbolGlyph(this.advancedOpen ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
          .fontSize(18).fontColor([$r('sys.color.icon_secondary')])
      }
      .width('100%')
      .onClick(() => this.toggleAdvanced())

      if (this.advancedOpen) {
        Text($r('app.string.custom_client_explained')).fontSize(14).fontColor($r('sys.color.font_secondary'))
        Button($r('app.string.client_help_link'), { buttonStyle: ButtonStyleMode.TEXTUAL })
          .padding(0)
          .onClick(() => this.getUIContext().getRouter().pushUrl({ url: 'pages/ClientHelp' }))
        Text($r('app.string.client_id')).fontSize(16)
        TextInput({ text: this.clientIdInput, placeholder: $r('app.string.client_id_hint') })
          .enabled(this.ready && !this.signedIn && !this.busy)
          .onChange((value: string) => {
            this.clientIdInput = value;
          })
        Text($r('app.string.client_secret')).fontSize(16)
        TextInput({ text: this.clientSecretInput })
          .type(InputType.Password)
          .enabled(this.ready && !this.signedIn && !this.busy)
          .onChange((value: string) => {
            this.clientSecretInput = value;
          })
        if (this.signedIn) {
          Text($r('app.string.custom_client_signed_in')).fontSize(14).fontColor($r('sys.color.font_secondary'))
        } else if (this.customClient) {
          Text($r('app.string.custom_client_in_use')).fontSize(14).fontColor($r('sys.color.font_secondary'))
        }
        Row({ space: 8 }) {
          Button($r('app.string.save'))
            .enabled(this.ready && !this.signedIn && !this.busy)
            .onClick(() => this.saveClient(this.clientIdInput, this.clientSecretInput))
          if (this.customClient) {
            Button($r('app.string.use_built_in_client'), { buttonStyle: ButtonStyleMode.NORMAL })
              .enabled(this.ready && !this.signedIn && !this.busy)
              .onClick(() => this.saveClient('', ''))
          }
        }
      }
    }
    .attributeModifier(CARD)
  }

  @Builder
  calendarRow(c: SelectedCalendar) {
    Row({ space: 8 }) {
      Circle().width(10).height(10).fill(c.color || '#4285F4')
      Column() {
        Text(c.name).fontSize(16)
        if (c.readOnly) {
          Text($r('app.string.read_only')).fontSize(12).fontColor($r('sys.color.font_secondary'))
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Toggle({ type: ToggleType.Switch, isOn: this.isSelected(c.id) })
        .enabled(!this.busy)
        .onChange((on: boolean) => {
          if (on !== this.isSelected(c.id)) {
            this.toggle(c, on);
          }
        })
    }
    .width('100%')
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 12 }) {
          sectionTitle($r('app.string.google_account'))
          if (this.signedIn) {
            Text(this.email).fontSize(18).fontWeight(FontWeight.Medium)
            if (!this.contactsAllowed || !this.calendarAllowed) {
              Text($r('app.string.missing_access')).fontSize(14).fontColor($r('sys.color.warning'))
              Button($r('app.string.allow_access')).enabled(this.ready && !this.busy).onClick(() => this.signIn())
            }
            Button($r('app.string.sign_out'), { buttonStyle: ButtonStyleMode.NORMAL })
              .enabled(!this.busy)
              .onClick(() => this.signOut())
          } else {
            Text($r('app.string.intro')).fontSize(16)
            Button($r('app.string.sign_in')).width('100%')
              .enabled(this.ready && !this.busy)
              .onClick(() => this.signIn())
          }
        }
        .attributeModifier(CARD)

        Column({ space: 12 }) {
          sectionTitle($r('app.string.tab_contacts'))
          this.modePicker($r('app.string.sync_direction'), this.contactsMode,
            (m: string) => AppServices.get().setContactsMode(m), this.ready)
        }
        .attributeModifier(CARD)

        Column({ space: 12 }) {
          sectionTitle($r('app.string.tab_calendar'))
          this.modePicker($r('app.string.sync_direction'), this.calendarMode,
            (m: string) => AppServices.get().setCalendarMode(m), this.ready)
          Text($r('app.string.calendar_explained')).fontSize(14).fontColor($r('sys.color.font_secondary'))
          if (this.available.length > 0) {
            ForEach(this.available, (c: SelectedCalendar) => {
              this.calendarRow(c)
            }, (c: SelectedCalendar) => c.id)
          } else {
            ForEach(this.selected, (c: SelectedCalendar) => {
              this.calendarRow(c)
            }, (c: SelectedCalendar) => c.id)
            Button($r('app.string.choose_calendars'), { buttonStyle: ButtonStyleMode.NORMAL })
              .enabled(this.signedIn && this.calendarAllowed && !this.busy)
              .onClick(() => this.loadCalendars())
          }
        }
        .attributeModifier(CARD)

        Column({ space: 12 }) {
          sectionTitle($r('app.string.app_section'))
          this.languagePicker()
        }
        .attributeModifier(CARD)

        this.advancedSection()

        if (this.message !== '') {
          Text(this.message).fontSize(14).width('100%').fontColor($r('sys.color.warning'))
        }

        Button($r('app.string.about_and_help'), { buttonStyle: ButtonStyleMode.TEXTUAL })
          .onClick(() => this.getUIContext().getRouter().pushUrl({ url: 'pages/About' }))
      }
      .padding(16)
      .constraintSize({ maxWidth: 600 })
      .onAreaChange((_old: Area, area: Area) => {
        this.narrow = Number(area.width) < NARROW_WIDTH;
      })
    }
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }
}
