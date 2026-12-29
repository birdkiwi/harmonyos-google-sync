/** Progress bar or spinner while busy, then the last message. */
@Component
export struct SyncStatus {
  @Prop busy: boolean = false;
  @Prop done: number = 0;
  @Prop total: number = 0;
  @Prop message: string = '';
  @Prop isError: boolean = false;

  build() {
    Column({ space: 12 }) {
      if (this.busy && this.total > 0) {
        Progress({ value: this.done, total: this.total, type: ProgressType.Linear }).width('100%')
      } else if (this.busy) {
        LoadingProgress().width(40).height(40)
      }
      if (this.message !== '') {
        Text(this.message).fontSize(14).width('100%')
          .fontColor(this.isError ? $r('sys.color.warning') : $r('sys.color.font_secondary'))
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }
}
