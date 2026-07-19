import { ReaderSettings, FontFamily } from '../model/ReaderSettings';

/**
 * 仿真翻页单页数据
 */
export interface SimPageItem {
  text: string;
  paragraphIndex: number;
}
export interface SimPage {
  chapterIndex: number;
  pageIndex: number;
  isChapterStart: boolean;
  title: string;
  items: SimPageItem[];
}

/**
 * 单页渲染组件（独立 @Component，保证 @Prop 响应式）
 *
 * - 章节首页显示标题（fontSize 20 Bold，居中），非首页顶部留 6vp 间隔
 * - 段首缩进通过文本前加"　　"全角空格实现，MeasureText 可精确测量
 * - 支持 TTS 高亮、长按朗读
 * - 内容超出用 clip(true) 裁剪
 */
@Component
export struct SimPageView {
  @Prop page: SimPage;
  @Prop settings: ReaderSettings;
  @Prop bgColor: ResourceColor;
  @Prop textColor: ResourceColor;
  @Prop highlightColor: ResourceColor;
  @Prop highlightChapterIdx: number = -1;
  @Prop highlightParagraphIdx: number = -1;
  onParagraphLongPress: (chapterIdx: number, paragraphIdx: number) => void = () => {};

  private fontValue(): string {
    switch (this.settings.fontFamily) {
      case FontFamily.HEITI: return 'sans-serif';
      case FontFamily.SONGTI: return 'serif';
      case FontFamily.KAITI: return 'cursive';
      case FontFamily.MONO: return 'monospace';
      default: return 'HarmonyOS Sans';
    }
  }

  private isHighlighted(paraIdx: number): boolean {
    return this.highlightChapterIdx === this.page.chapterIndex
      && this.highlightParagraphIdx === paraIdx;
  }

  private lineH(): number {
    return this.settings.fontSize * 1.15
      + this.settings.fontSize * Math.max(0, this.settings.lineSpacing - 1);
  }

  build() {
    Column() {
      if (this.page.isChapterStart) {
        Text(this.page.title)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.textColor)
          .fontFamily(this.fontValue())
          .width('100%')
          .padding({ top: 12, bottom: 12, left: this.settings.sideMargin, right: this.settings.sideMargin })
          .textAlign(TextAlign.Center)
      } else {
        Column().height(6)
      }

      Column() {
        ForEach(this.page.items, (item: SimPageItem, itemIdx: number) => {
          Text(item.text)
            .fontSize(this.settings.fontSize)
            .lineHeight(this.lineH())
            .fontColor(this.textColor)
            .fontFamily(this.fontValue())
            .width('100%')
            .textAlign(TextAlign.Start)
            .backgroundColor(this.isHighlighted(item.paragraphIndex)
              ? this.highlightColor : Color.Transparent)
            .animation({ duration: 200, curve: Curve.EaseOut })
            .borderRadius(4)
            .margin({
              top: itemIdx > 0 && this.settings.paraSpacing
                ? Math.round(this.settings.fontSize * 0.7) : 0
            })
            .gesture(
              LongPressGesture()
                .onAction(() => {
                  this.onParagraphLongPress(this.page.chapterIndex, item.paragraphIndex);
                })
            )
        }, (item: SimPageItem, itemIdx: number) =>
          `${this.page.chapterIndex}_${this.page.pageIndex}_${itemIdx}_${item.paragraphIndex}`)
      }
      .width('100%')
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      .padding({ left: this.settings.sideMargin, right: this.settings.sideMargin, bottom: 6 })
      .clip(true)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.bgColor)
  }
}
