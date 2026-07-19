import { BottomTabBar, TabKey } from '../components/BottomTabBar';
import { BookShelfPage } from './BookShelfPage';
import { LibraryPage } from './LibraryPage';
import { ProfilePage } from './ProfilePage';
import { window, router } from '@kit.ArkUI';
import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { ContinueService } from '../service/ContinueService';
import { Logger } from '../utils/Logger';

/**
 * 主框架：三页滑动切换 + 底部导航
 *
 * Bug1修复：Swiper 切换时通过 refreshTrigger 通知子页面刷新数据
 * Bug2修复：书架多选加「移出书架」，书库多选加「删除」
 *
 * 上架审核修复：currentTab 用 @StorageLink 持久化到 AppStorage，
 * 避免系统深色模式切换触发组件重建时丢失 Tab 状态、跳回书库
 */
@Entry
@Component
struct Index {
  // 当前 Tab 索引持久化到 AppStorage，深色模式重建后能恢复
  @StorageLink('currentTabIndex') currentTabIndex: number = 1;
  // 底部导航条高度（来自 EntryAbility）
  @StorageProp('navigationBarHeight') navBarHeight: number = 0;
  // 书库多选模式状态
  @Provide('libraryMultiSelect') isLibraryMultiSelect: boolean = false;
  @Provide('librarySelectedCount') librarySelectedCount: number = 0;
  // 书库动作：1=全选 2=加入书架 3=取消 4=删除 5=分享
  @Provide('libraryAction') libraryAction: number = 0;
  // 书架多选模式状态
  @Provide('shelfMultiSelect') isShelfMultiSelect: boolean = false;
  @Provide('shelfSelectedCount') shelfSelectedCount: number = 0;
  // 书架动作：1=全选 2=移入分组 3=取消 4=移出书架 5=分享
  @Provide('shelfAction') shelfAction: number = 0;
  // 分组视图多选模式状态
  @Provide('groupViewMultiSelect') isGroupViewMultiSelect: boolean = false;
  @Provide('groupViewSelectedCount') groupViewSelectedCount: number = 0;
  // 分组视图动作：1=全选 2=取消 3=移出分组 4=分享
  @Provide('groupViewAction') groupViewAction: number = 0;
  // Bug1修复：刷新触发器，切换页面时递增，子页面 @Watch 监听后刷新
  @Provide('refreshTrigger') refreshTrigger: number = 0;
  // Swiper 控制器
  private swiperController: SwiperController = new SwiperController();
  private ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;

  async aboutToAppear() {
    await this.resetSystemBarColor();
    // AppStorage 初始化默认值（首次启动默认书库）
    if (!AppStorage.has('currentTabIndex')) {
      AppStorage.setOrCreate('currentTabIndex', 1);
    }
    // 监听 EntryAbility onNewWant（分享接收热启动 / 接续热启动）
    // 收到事件时刷新子页面，让 LibraryPage/BookShelfPage 重新拉取书库显示新书
    try {
      this.ctx.eventHub.on('onNewWant', () => {
        Logger.info('Index', 'onNewWant event, refreshTrigger++');
        this.refreshTrigger++;
      });
      this.ctx.eventHub.on('shareReceived', () => {
        Logger.info('Index', 'shareReceived event, refreshTrigger++');
        // 提示文案由 ShareReceiveService 直接显示（区分新增/已存在）
        // 这里只负责刷新书库列表
        this.refreshTrigger++;
      });
    } catch (e) { /* 忽略 */ }
    // 处理应用接续：若目的端启动时带有 pending continue 上下文，
    // 直接跳转 ReaderPage 消费接续数据（ReaderPage.aboutToAppear 会调用 consumeContext）
    this.handleContinueIfNeeded();
  }

  aboutToDisappear() {
    try {
      this.ctx.eventHub.off('onNewWant');
      this.ctx.eventHub.off('shareReceived');
    } catch (e) { /* 忽略 */ }
  }

  /**
   * 检测是否有待消费的接续上下文，有则跳转 ReaderPage
   * 接续时目的端启动 mainElement=Index，若不跳转则 ReaderPage.consumeContext 永不调用
   */
  private handleContinueIfNeeded(): void {
    const ctx = ContinueService.peekContext();
    if (ctx) {
      // pending 标记保留，ReaderPage.aboutToAppear 中 consumeContext 会真正消费
      router.pushUrl({
        url: 'pages/ReaderPage',
        params: { bookId: ctx.bookId }
      });
    }
  }

  onPageShow() {
    this.resetSystemBarColor();
    setTimeout(() => { this.resetSystemBarColor(); }, 100);
    setTimeout(() => { this.resetSystemBarColor(); }, 300);
    // 接续失败回退到 Index 时，AppStorage 中 currentTabIndex 已被设为 0（书架）
    // 但 Swiper.index() 只在 build 时生效，需要主动 changeIndex 同步
    // 用 setTimeout 等待 Swiper 初始化完成
    setTimeout((): void => {
      try {
        this.swiperController.changeIndex(this.currentTabIndex);
      } catch (e) { /* 忽略：Swiper 未初始化 */ }
    }, 50);
    // 从阅读器返回时触发子页面刷新（更新最近阅读排序）
    this.refreshTrigger++;
  }

  // 索引转 TabKey
  private tabKeyOfIndex(idx: number): TabKey {
    if (idx === 0) return 'shelf';
    if (idx === 2) return 'profile';
    return 'library';
  }
  // TabKey 转索引
  private indexOfTabKey(tab: TabKey): number {
    if (tab === 'shelf') return 0;
    if (tab === 'profile') return 2;
    return 1;
  }

  private async resetSystemBarColor(): Promise<void> {
    try {
      const win = await window.getLastWindow(this.ctx);
      await win.setWindowLayoutFullScreen(true);
      // 状态栏/导航条背景色保持透明，由 Stack 的 expandSafeArea 背景色覆盖
      // 这样 ReaderPage 退出动画期间，Index 的 app_bg 通过 expandSafeArea 覆盖状态栏区域，
      // 与 ReaderPage 的淡出同步过渡，避免顶部瞬间变白
      const isDark = this.ctx.config?.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      const barContent = isDark ? '#FFFFFF' : '#000000';
      await win.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: barContent,
        navigationBarColor: '#00000000',
        navigationBarContentColor: barContent
      });
    } catch (e) {
      // 忽略
    }
  }

  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      // 内容区：三页滑动切换
      Swiper(this.swiperController) {
        // 页1：书架
        BookShelfPage()
        // 页2：书库
        LibraryPage()
        // 页3：我的
        ProfilePage()
      }
      .index(this.currentTabIndex) // 从持久化状态恢复，避免深色模式重建后跳页
      .loop(false)
      .indicator(false)
      .duration(300)
      .onChange((index: number) => {
        this.currentTabIndex = index;
        // Bug1修复：切换页面时触发刷新
        this.refreshTrigger++;
      })
      .width('100%')
      .height('100%')
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])

      // 底部：根据多选模式显示不同操作栏
      if (this.isLibraryMultiSelect) {
        this.libraryMultiSelectBar()
      } else if (this.isShelfMultiSelect) {
        this.shelfMultiSelectBar()
      } else if (this.isGroupViewMultiSelect) {
        this.groupViewMultiSelectBar()
      } else {
        BottomTabBar({
          currentTab: this.tabKeyOfIndex(this.currentTabIndex),
          onTabChange: (tab: TabKey) => {
            this.currentTabIndex = this.indexOfTabKey(tab);
            this.swiperController.changeIndex(this.currentTabIndex);
          }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.app_bg'))
    // 背景色覆盖状态栏和导航条区域，与 ReaderPage 的 expandSafeArea 配合
    // 转场动画时两个页面的背景色通过 opacity 同步混合，避免顶部色差/闪烁
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  // 书库多选操作栏：取消/全选/加入书架/删除
  @Builder
  libraryMultiSelectBar() {
    Row() {
      Text('取消')
        .fontSize(15)
        .fontColor($r('app.color.text_secondary'))
        .padding({ left: 16, right: 8 })
        .onClick(() => { this.libraryAction = 3; })

      Text(`已选 ${this.librarySelectedCount}`)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
        .textAlign(TextAlign.Center)

      Text('全选')
        .fontSize(15)
        .fontColor($r('app.color.primary_color'))
        .padding({ left: 8, right: 8 })
        .onClick(() => { this.libraryAction = 1; })

      Text('加入书架')
        .fontSize(14)
        .fontColor(Color.White)
        .fontWeight(FontWeight.Bold)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor($r('app.color.primary_color'))
        .margin({ right: 8 })
        .onClick(() => { this.libraryAction = 2; })

      Text('分享')
        .fontSize(14)
        .fontColor($r('app.color.primary_color'))
        .fontWeight(FontWeight.Bold)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor($r('app.color.card_bg'))
        .border({ width: 1, color: $r('app.color.primary_color') })
        .margin({ right: 8 })
        .onClick(() => { this.libraryAction = 5; })

      Text('删除')
        .fontSize(14)
        .fontColor(Color.White)
        .fontWeight(FontWeight.Bold)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor('#E55A2B')
        .margin({ right: 16 })
        .onClick(() => { this.libraryAction = 4; })
    }
    .width('100%')
    .height($r('app.float.tab_height'))
    .padding({ bottom: Math.max(28, this.navBarHeight) })
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(VerticalAlign.Center)
    .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
    .backgroundColor($r('app.color.tab_bg_start'))
    .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  // 书架多选操作栏：取消/全选/移入分组/移出书架
  @Builder
  shelfMultiSelectBar() {
    Row() {
      Text('取消')
        .fontSize(15)
        .fontColor($r('app.color.text_secondary'))
        .padding({ left: 16, right: 8 })
        .onClick(() => { this.shelfAction = 3; })

      Text(`已选 ${this.shelfSelectedCount}`)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
        .textAlign(TextAlign.Center)

      Text('全选')
        .fontSize(15)
        .fontColor($r('app.color.primary_color'))
        .padding({ left: 8, right: 8 })
        .onClick(() => { this.shelfAction = 1; })

      Text('移入分组')
        .fontSize(14)
        .fontColor(Color.White)
        .fontWeight(FontWeight.Bold)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor($r('app.color.primary_color'))
        .margin({ right: 8 })
        .onClick(() => { this.shelfAction = 2; })

      Text('分享')
        .fontSize(14)
        .fontColor($r('app.color.primary_color'))
        .fontWeight(FontWeight.Bold)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor($r('app.color.card_bg'))
        .border({ width: 1, color: $r('app.color.primary_color') })
        .margin({ right: 8 })
        .onClick(() => { this.shelfAction = 5; })

      Text('移出书架')
        .fontSize(14)
        .fontColor(Color.White)
        .fontWeight(FontWeight.Bold)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor('#E55A2B')
        .margin({ right: 16 })
        .onClick(() => { this.shelfAction = 4; })
    }
    .width('100%')
    .height($r('app.float.tab_height'))
    .padding({ bottom: Math.max(28, this.navBarHeight) })
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(VerticalAlign.Center)
    .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
    .backgroundColor($r('app.color.tab_bg_start'))
    .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }

  // 分组视图多选操作栏：取消/全选/移出分组
  @Builder
  groupViewMultiSelectBar() {
    Row() {
      Text('取消')
        .fontSize(15)
        .fontColor($r('app.color.text_secondary'))
        .padding({ left: 16, right: 8 })
        .onClick(() => { this.groupViewAction = 2; })

      Text(`已选 ${this.groupViewSelectedCount}`)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
        .textAlign(TextAlign.Center)

      Text('全选')
        .fontSize(15)
        .fontColor($r('app.color.primary_color'))
        .padding({ left: 8, right: 8 })
        .onClick(() => { this.groupViewAction = 1; })

      Text('分享')
        .fontSize(14)
        .fontColor($r('app.color.primary_color'))
        .fontWeight(FontWeight.Bold)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor($r('app.color.card_bg'))
        .border({ width: 1, color: $r('app.color.primary_color') })
        .margin({ right: 8 })
        .onClick(() => { this.groupViewAction = 4; })

      Text('移出分组')
        .fontSize(14)
        .fontColor(Color.White)
        .fontWeight(FontWeight.Bold)
        .padding({ left: 12, right: 12, top: 8, bottom: 8 })
        .borderRadius(16)
        .backgroundColor('#E55A2B')
        .margin({ right: 16 })
        .onClick(() => { this.groupViewAction = 3; })
    }
    .width('100%')
    .height($r('app.float.tab_height'))
    .padding({ bottom: Math.max(28, this.navBarHeight) })
    .justifyContent(FlexAlign.SpaceBetween)
    .alignItems(VerticalAlign.Center)
    .backgroundBlurStyle(BlurStyle.COMPONENT_REGULAR)
    .backgroundColor($r('app.color.tab_bg_start'))
    .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
