/**
 * 空状态占位组件
 */
@Component
export struct EmptyState {
  @Prop title: string;
  @Prop desc: string;
  @Prop iconColor: string = '#CCCCCC';

  build() {
    Column() {
      // 简单图标占位（书页几何形状）
      Column() {
        Row()
          .width(50)
          .height(6)
          .borderRadius(3)
          .backgroundColor(this.iconColor)
          .margin({ bottom: 6 })
        Row()
          .width(70)
          .height(6)
          .borderRadius(3)
          .backgroundColor(this.iconColor)
          .margin({ bottom: 6 })
        Row()
          .width(40)
          .height(6)
          .borderRadius(3)
          .backgroundColor(this.iconColor)
      }
      .width(120)
      .height(120)
      .borderRadius(60)
      .backgroundColor('#F0F0F2')
      .justifyContent(FlexAlign.Center)
      .margin({ bottom: 16 })

      Text(this.title)
        .fontSize($r('app.float.title_font_size'))
        .fontColor($r('app.color.text_secondary'))
        .fontWeight(FontWeight.Medium)

      Text(this.desc)
        .fontSize($r('app.float.small_font_size'))
        .fontColor($r('app.color.text_tertiary'))
        .margin({ top: 8 })
        .textAlign(TextAlign.Center)
        .maxLines(2)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 32, right: 32 })
  }
}
