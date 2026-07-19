import { BookInfo } from '../model/BookInfo';

/**
 * 书本网格卡片
 *
 * 显示：彩色封面 + 书名（最多2行）+ 作者
 * 支持多选模式：右上角圆形选择指示器
 */
@Component
export struct BookCard {
  @Prop book: BookInfo;
  @Prop isMultiSelectMode: boolean = false;
  @Prop isSelected: boolean = false;
  onBookClick: (book: BookInfo) => void = () => {};
  onBookLongPress: (book: BookInfo) => void = () => {};

  build() {
    Column() {
      // 封面区域
      Stack({ alignContent: Alignment.TopEnd }) {
        Column() {
          // 书名作为封面装饰
          Text(this.book.title.charAt(0))
            .fontSize(36)
            .fontColor(Color.White)
            .fontWeight(FontWeight.Bold)
            .margin({ top: 16 })
          Text(this.book.title)
            .fontSize(12)
            .fontColor(Color.White)
            .margin({ top: 8, left: 8, right: 8 })
            .maxLines(2)
            .textAlign(TextAlign.Center)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.book.author)
            .fontSize(10)
            .fontColor('#CCFFFFFF')
            .margin({ bottom: 12, left: 8, right: 8 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .height('100%')
        .borderRadius($r('app.float.book_cover_radius'))
        .backgroundColor(this.book.coverColor)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)

        // 多选指示器
        if (this.isMultiSelectMode) {
          Row() {
            if (this.isSelected) {
              Text('✓')
                .fontSize(14)
                .fontColor(Color.White)
                .fontWeight(FontWeight.Bold)
            }
          }
          .width(22)
          .height(22)
          .borderRadius(11)
          .backgroundColor(this.isSelected ? $r('app.color.primary_color') : '#CCFFFFFF')
          .border({ width: 1.5, color: Color.White })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .margin({ top: 6, right: 6 })
        }
      }
      .width('100%')
      .aspectRatio(0.71)

      // 书名
      Text(this.book.title)
        .fontSize($r('app.float.small_font_size'))
        .fontColor($r('app.color.text_primary'))
        .margin({ top: 6 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      // 章节数
      Text(`${this.book.chapterCount} 章`)
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .margin({ top: 2 })
        .width('100%')
    }
    .width('100%')
    .onClick(() => this.onBookClick(this.book))
    .gesture(
      LongPressGesture()
        .onAction(() => this.onBookLongPress(this.book))
    )
  }
}
