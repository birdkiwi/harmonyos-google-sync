import { bundleManager } from '@kit.AbilityKit';
import { CARD } from '../view/Styles';

interface Section {
  title: Resource;
  body: Resource;
}

const SECTIONS: Section[] = [
  { title: $r('app.string.manual_sign_in_title'), body: $r('app.string.manual_sign_in_body') },
  { title: $r('app.string.manual_direction_title'), body: $r('app.string.manual_direction_body') },
  { title: $r('app.string.manual_contacts_title'), body: $r('app.string.manual_contacts_body') },
  { title: $r('app.string.manual_calendar_title'), body: $r('app.string.manual_calendar_body') },
  { title: $r('app.string.manual_sync_title'), body: $r('app.string.manual_sync_body') },
  { title: $r('app.string.manual_privacy_title'), body: $r('app.string.manual_privacy_body') },
  { title: $r('app.string.manual_tip_title'), body: $r('app.string.manual_tip_body') }
];

/** App name, version and a short guide to how sync works. */
@Entry
@Component
struct About {
  @State version: string = '';

  aboutToAppear(): void {
    try {
      this.version = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT).versionName;
    } catch (e) {
      this.version = '';
    }
  }

  build() {
    Column() {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.chevron_left')).fontSize(24).fontColor([$r('sys.color.icon_primary')])
        Text($r('app.string.about')).fontSize(20).fontWeight(FontWeight.Medium)
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .onClick(() => this.getUIContext().getRouter().back())

      Scroll() {
        Column({ space: 16 }) {
          Column({ space: 4 }) {
            Text($r('app.string.app_name')).fontSize(20).fontWeight(FontWeight.Medium)
            if (this.version !== '') {
              Text($r('app.string.version', this.version)).fontSize(14).fontColor($r('sys.color.font_secondary'))
            }
            Text($r('app.string.module_desc')).fontSize(16).margin({ top: 8 })
          }
          .attributeModifier(CARD)

          Text($r('app.string.how_it_works')).fontSize(18).fontWeight(FontWeight.Medium).width('100%')
          ForEach(SECTIONS, (s: Section) => {
            Column({ space: 6 }) {
              Text(s.title).fontSize(16).fontWeight(FontWeight.Medium)
              Text(s.body).fontSize(15).fontColor($r('sys.color.font_secondary')).lineHeight(22)
            }
            .attributeModifier(CARD)
          }, (s: Section) => s.title.id.toString())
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
