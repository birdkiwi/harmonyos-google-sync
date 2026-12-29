import { PlanSummary } from '../sync/Planner';
import { CARD } from './Styles';
import { tr } from '../util/Strings';

const NAMES_SHOWN: number = 5;

function names(list: string[]): string {
  const shown: string = list.slice(0, NAMES_SHOWN).join(', ');
  return list.length > NAMES_SHOWN ? tr('names_and_more', shown, list.length - NAMES_SHOWN) : shown;
}

/** Shows what a sync is about to do and waits for the user's decision. */
@Component
export struct ReviewCard {
  @Prop summary: PlanSummary;
  onApply: () => void = () => {};
  onCancel: () => void = () => {};

  @Builder
  row(label: ResourceStr, count: number, warning: boolean) {
    if (count > 0) {
      Row() {
        Text(label).fontSize(16).layoutWeight(1)
          .fontColor(warning ? $r('sys.color.warning') : $r('sys.color.font_primary'))
        Text(count.toString()).fontSize(16).fontWeight(FontWeight.Medium)
          .fontColor(warning ? $r('sys.color.warning') : $r('sys.color.font_primary'))
      }
      .width('100%')
    }
  }

  build() {
    Column({ space: 12 }) {
      Text($r('app.string.review_title')).fontSize(18).fontWeight(FontWeight.Medium)
      this.row($r('app.string.review_add_device'), this.summary.addDevice, false)
      this.row($r('app.string.review_update_device'), this.summary.updateDevice, false)
      this.row($r('app.string.review_add_google'), this.summary.addGoogle, false)
      this.row($r('app.string.review_update_google'), this.summary.updateGoogle, false)
      this.row($r('app.string.review_delete_device'), this.summary.deleteDevice.length, true)
      if (this.summary.deleteDevice.length > 0) {
        Text(names(this.summary.deleteDevice)).fontSize(14).fontColor($r('sys.color.font_secondary'))
      }
      this.row($r('app.string.review_delete_google'), this.summary.deleteGoogle.length, true)
      if (this.summary.deleteGoogle.length > 0) {
        Text(names(this.summary.deleteGoogle)).fontSize(14).fontColor($r('sys.color.font_secondary'))
      }
      Row({ space: 12 }) {
        Button($r('app.string.cancel'), { buttonStyle: ButtonStyleMode.NORMAL })
          .layoutWeight(1)
          .onClick(() => this.onCancel())
        Button($r('app.string.apply')).layoutWeight(1).onClick(() => this.onApply())
      }
      .width('100%')
    }
    .attributeModifier(CARD)
  }
}
