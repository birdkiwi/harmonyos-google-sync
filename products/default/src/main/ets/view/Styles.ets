/** Rounded panel used for every section. Shared as a modifier: @Extend cannot be exported. */
export class CardStyle implements AttributeModifier<ColumnAttribute> {
  applyNormalAttribute(instance: ColumnAttribute): void {
    instance
      .width('100%')
      .padding(16)
      .borderRadius(16)
      .alignItems(HorizontalAlign.Start)
      .backgroundColor($r('sys.color.comp_background_primary'));
  }
}

export const CARD: CardStyle = new CardStyle();

@Builder
export function sectionTitle(text: ResourceStr) {
  Text(text).fontSize(14).fontColor($r('sys.color.font_secondary'))
}
