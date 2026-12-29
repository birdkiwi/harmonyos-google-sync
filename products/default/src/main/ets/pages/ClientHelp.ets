import { common } from '@kit.AbilityKit';
import { CALENDAR_SCOPE, CONTACTS_SCOPE } from '../config/GoogleConfig';
import { CARD } from '../view/Styles';

const CONSOLE_URL: string = 'https://console.cloud.google.com/';

interface Step {
  title: Resource;
  body: Resource;
  /** Text to copy into the console, shown under the body. */
  code?: string;
}

const STEPS: Step[] = [
  { title: $r('app.string.client_help_project_title'), body: $r('app.string.client_help_project_body') },
  { title: $r('app.string.client_help_apis_title'), body: $r('app.string.client_help_apis_body') },
  { title: $r('app.string.client_help_consent_title'), body: $r('app.string.client_help_consent_body') },
  { title: $r('app.string.client_help_users_title'), body: $r('app.string.client_help_users_body') },
  {
    title: $r('app.string.client_help_scopes_title'), body: $r('app.string.client_help_scopes_body'),
    code: `${CONTACTS_SCOPE}\n${CALENDAR_SCOPE}`
  },
  { title: $r('app.string.client_help_client_title'), body: $r('app.string.client_help_client_body') },
  { title: $r('app.string.client_help_enter_title'), body: $r('app.string.client_help_enter_body') },
  { title: $r('app.string.client_help_warning_title'), body: $r('app.string.client_help_warning_body') },
  { title: $r('app.string.client_help_expiry_title'), body: $r('app.string.client_help_expiry_body') },
  { title: $r('app.string.client_help_privacy_title'), body: $r('app.string.client_help_privacy_body') }
];

/** Step-by-step guide to creating a Desktop app client for Advanced settings. */
@Entry
@Component
struct ClientHelp {
  private openConsole(): void {
    (this.getUIContext().getHostContext() as common.UIAbilityContext)
      .openLink(CONSOLE_URL, { appLinkingOnly: false })
      .catch(() => {
        // No browser: the address is in step 1.
      });
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([$r('sys.color.icon_primary')])
        Text($r('app.string.client_help_title')).fontSize(20).fontWeight(FontWeight.Medium)
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .onClick(() => this.getUIContext().getRouter().back())

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 12 }) {
            Text($r('app.string.client_help_intro')).fontSize(16).lineHeight(22)
            Button($r('app.string.client_help_open_console')).width('100%')
              .onClick(() => this.openConsole())
          }
          .attributeModifier(CARD)

          ForEach(STEPS, (s: Step) => {
            Column({ space: 6 }) {
              Text(s.title).fontSize(16).fontWeight(FontWeight.Medium)
              Text(s.body).fontSize(15).fontColor($r('sys.color.font_secondary')).lineHeight(22)
                .copyOption(CopyOptions.LocalDevice)
              if (s.code) {
                Text(s.code)
                  .fontSize(13)
                  .fontFamily('monospace')
                  .lineHeight(20)
                  .copyOption(CopyOptions.LocalDevice)
                  .width('100%')
                  .padding(12)
                  .margin({ top: 6 })
                  .borderRadius(8)
                  .backgroundColor($r('sys.color.comp_background_tertiary'))
              }
            }
            .attributeModifier(CARD)
          }, (s: Step) => s.title.id.toString())
        }
        .padding({ left: 16, right: 16, bottom: 24 })
        .constraintSize({ maxWidth: 600 })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('sys.color.background_secondary'))
  }
}
