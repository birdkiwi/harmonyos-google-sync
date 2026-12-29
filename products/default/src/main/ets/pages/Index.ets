import { common } from '@kit.AbilityKit';
import { AppServices, exclusive, KEY_BUSY, KEY_READY } from '../AppServices';
import { CalendarTab } from '../view/CalendarTab';
import { ContactsTab } from '../view/ContactsTab';
import { SettingsTab } from '../view/SettingsTab';

const TAB_SETTINGS: number = 2;

@Entry
@Component
struct Index {
  @StorageLink('oauthRedirect') @Watch('onRedirect') redirect: string = '';
  @StorageProp(KEY_READY) ready: boolean = false;
  @StorageProp(KEY_BUSY) @Watch('onRedirect') busy: boolean = false;
  @State tab: number = 0;
  @State error: string = '';
  private controller: TabsController = new TabsController();

  aboutToAppear(): void {
    AppServices.init(this.getUIContext().getHostContext() as common.UIAbilityContext).then((s: AppServices) => {
      AppStorage.setOrCreate<boolean>(KEY_READY, true);
      AppServices.changed();
      // Nothing to sync before signing in: start where that happens.
      if (!s.auth.isSignedIn()) {
        this.show(TAB_SETTINGS);
      }
      this.onRedirect();
    }).catch((e: Error) => {
      this.error = e.message;
    });
  }

  private show(index: number): void {
    this.tab = index;
    this.controller.changeIndex(index);
  }

  /** The browser hands the Google sign-in result to the app. */
  onRedirect(): void {
    if (this.redirect === '' || !this.ready || this.busy) {
      return;
    }
    const uri: string = this.redirect;
    this.redirect = '';
    exclusive(() => AppServices.get().auth.finishSignIn(uri)).then((error: string) => {
      this.error = error;
    });
  }

  @Builder
  tabBar(index: number, label: ResourceStr, icon: Resource) {
    Column({ space: 4 }) {
      SymbolGlyph(icon).fontSize(24)
        .fontColor([this.tab === index ? $r('sys.color.brand') : $r('sys.color.icon_secondary')])
      Text(label).fontSize(12)
        .fontColor(this.tab === index ? $r('sys.color.brand') : $r('sys.color.font_secondary'))
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
  }

  build() {
    Column() {
      if (this.error !== '') {
        Text(this.error).fontSize(14).fontColor($r('sys.color.warning')).padding(16).width('100%')
          .onClick(() => {
            this.error = '';
          })
      }
      Tabs({ barPosition: BarPosition.End, index: this.tab, controller: this.controller }) {
        TabContent() {
          ContactsTab()
        }
        .tabBar(this.tabBar(0, $r('app.string.tab_contacts'), $r('sys.symbol.person_2')))

        TabContent() {
          CalendarTab({ onOpenSettings: () => this.show(TAB_SETTINGS) })
        }
        .tabBar(this.tabBar(1, $r('app.string.tab_calendar'), $r('sys.symbol.calendar')))

        TabContent() {
          SettingsTab()
        }
        .tabBar(this.tabBar(TAB_SETTINGS, $r('app.string.tab_settings'), $r('sys.symbol.gearshape')))
      }
      .layoutWeight(1)
      .onChange((index: number) => {
        this.tab = index;
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
