/**
 * 沉浸光感底部 Tab Bar
 *
 * 使用 backgroundBlurStyle 实现毛玻璃模糊效果（沉浸光感）
 * - expandSafeArea 扩展到底部导航条区域
 * - 三个 Tab：书架 / 书库 / 我的
 *
 * 上架审核修复：
 * - 背景色走 $r() 资源限定词，深色模式自动切深底
 * - tab_text_normal 在深色下提亮，对比度 ≥ 4.5:1
 * - 底部加 navBarHeight padding，避让手势导航条 ≥ 28vp
 */

export type TabKey = 'shelf' | 'library' | 'profile';

@Component
export struct BottomTabBar {
  @Prop currentTab: TabKey;
  onTabChange: (tab: TabKey) => void = () => {};
  // 底部导航条高度（来自 EntryAbility 启动时获取的真实值）
  @StorageProp('navigationBarHeight') navBarHeight: number = 0;

  build() {
    Row() {
      this.tabItem('shelf', $r('app.string.tab_shelf'))
      this.tabItem('library', $r('app.string.tab_library'))
      this.tabItem('profile', $r('app.string.tab_profile'))
    }
    .width('100%')
    .height($r('app.float.tab_height'))
    .padding({ bottom: Math.max(28, this.navBarHeight) })
    .justifyContent(FlexAlign.SpaceAround)
    .alignItems(VerticalAlign.Center)
    // 沉浸光感：毛玻璃模糊 + 半透明背景（走资源限定词，深色自动切深底）
    .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
    .backgroundColor($r('app.color.tab_bg_start'))
    .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  @Builder
  tabItem(key: TabKey, label: ResourceStr) {
    Column() {
      // 顶部圆点指示器（选中时显示）
      Row()
        .width(6)
        .height(6)
        .borderRadius(3)
        .backgroundColor($r('app.color.primary_color'))
        .opacity(this.currentTab === key ? 1 : 0)
        .margin({ bottom: 4 })

      Text(label)
        .fontSize(14)
        .fontColor(this.currentTab === key
          ? $r('app.color.tab_text_active')
          : $r('app.color.tab_text_normal'))
        .fontWeight(this.currentTab === key ? FontWeight.Bold : FontWeight.Regular)

      // 底部下划线指示器
      Row()
        .width(this.currentTab === key ? 24 : 0)
        .height(2)
        .borderRadius(1)
        .backgroundColor($r('app.color.primary_color'))
        .margin({ top: 4 })
        .animation({ duration: 200, curve: Curve.EaseInOut })
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      if (this.currentTab !== key) {
        this.onTabChange(key);
      }
    })
  }
}
