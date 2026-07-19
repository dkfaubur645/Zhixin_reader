import { router } from '@kit.ArkUI';
import { PreferencesService } from '../service/PreferencesService';
import { BookLibraryService } from '../service/BookLibraryService';
import { BookInfo } from '../model/BookInfo';

/**
 * 统计卡片：独立组件，用 @Prop 保证数据响应式更新
 * （@Builder 方法参数在 ArkUI 中可能不响应 @State 变化，导致显示初始值 0）
 */
@Component
struct StatCard {
  @Prop icon: string = '';
  @Prop label: string = '';
  @Prop value: string = '';
  @Prop unit: string = '';

  build() {
    Row() {
      Text(this.icon)
        .fontSize(36)
        .margin({ right: 16 })
      Column({ space: 4 }) {
        Text(this.label)
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
        Row({ space: 4 }) {
          Text(this.value)
            .fontSize(34)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
          if (this.unit.length > 0) {
            Text(this.unit)
              .fontSize(16)
              .fontColor($r('app.color.text_secondary'))
              .margin({ bottom: 4 })
          }
        }
        .alignItems(VerticalAlign.Bottom)
      }
      .alignItems(HorizontalAlign.Start)
      Blank()
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 18 })
    .backgroundColor($r('app.color.card_bg'))
    .borderRadius(14)
    .border({ width: 0.5, color: $r('app.color.divider_color') })
    .alignItems(VerticalAlign.Center)
  }
}

@Component
export struct ProfilePage {
  @State totalBooks: number = 0;
  @State shelfBooks: number = 0;
  @State readMinutes: number = 0;
  @State showPrivacy: boolean = false;
  // 底部导航条高度（来自 EntryAbility），用于底部 TabBar 避让
  @StorageProp('navigationBarHeight') navBarHeight: number = 0;
  @Consume('refreshTrigger') @Watch('onRefreshTrigger') refreshTrigger: number;

  async aboutToAppear() {
    await this.refresh();
  }

  private onRefreshTrigger(): void {
    this.refresh();
  }

  // 注：ProfilePage 是子组件不是 @Entry，onPageShow 不会触发，依赖 @Watch 刷新

  private async refresh() {
    const all = await BookLibraryService.listAll();
    this.totalBooks = all.length;
    this.shelfBooks = all.filter((b: BookInfo) => b.inShelf).length;
    const stats = await PreferencesService.getInstance().getReadStats();
    this.readMinutes = stats.totalMinutes;
  }

  private formatReadTime(minutes: number): string {
    if (minutes < 60) return `${minutes} 分钟`;
    const h = Math.floor(minutes / 60);
    const m = minutes % 60;
    return m > 0 ? `${h} 小时 ${m} 分` : `${h} 小时`;
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 0 }) {
          Column().height(56)

          Text('我的')
            .fontSize(32)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
            .padding({ left: 20, right: 20, bottom: 20 })
            .textAlign(TextAlign.Start)

          Column({ space: 12 }) {
            StatCard({ icon: '📚', label: '总藏书', value: `${this.totalBooks}`, unit: '本' })
            StatCard({ icon: '📖', label: '已加入书架', value: `${this.shelfBooks}`, unit: '本' })
            StatCard({ icon: '⏱', label: '累计阅读', value: this.formatReadTime(this.readMinutes), unit: '' })
          }
          .width('100%')
          .padding({ left: 16, right: 16 })

          Column({ space: 0 }) {
            this.listItem('阅读设置', () => {
              router.pushUrl({ url: 'pages/SettingsPage' });
            })
            this.listItem('隐私协议', () => {
              this.showPrivacy = true;
            })
          }
          .width('100%')
          .margin({ left: 16, right: 16, top: 28 })
          .backgroundColor($r('app.color.card_bg'))
          .borderRadius(14)
          .border({ width: 0.5, color: $r('app.color.divider_color') })
        }
        .width('100%')
        .padding({ bottom: 82 + Math.max(28, this.navBarHeight) })
        .backgroundColor($r('app.color.app_bg'))
      }
      .scrollBar(BarState.Off)
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.app_bg'))

      if (this.showPrivacy) {
        this.privacyDialog()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.app_bg'))
  }

  @Builder
  listItem(label: string, action: () => void) {
    Row() {
      Text(label)
        .fontSize(17)
        .fontColor($r('app.color.text_primary'))
      Blank()
      Text('›')
        .fontSize(22)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 18, bottom: 18 })
    .onClick(() => action())
  }

  @Builder
  privacyDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .onClick(() => { this.showPrivacy = false; })

      Column({ space: 0 }) {
        Text('用户隐私协议')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ bottom: 18 })

        Scroll() {
          Column({ space: 12 }) {
            this.privacySection('一、纯本地运行',
              '执心阅读器是一款纯本地小说阅读器。所有的书籍文件、阅读进度、书签、设置等数据均存储在您的设备本地，不会上传到任何服务器。')
            this.privacySection('二、不收集个人信息',
              '本应用不收集、不存储、不传输任何个人身份信息、阅读内容或行为数据。您的阅读隐私完全由您自己掌控。')
            this.privacySection('三、无网络请求',
              '本应用不主动发起任何网络连接，不进行数据上报，不接入第三方统计、广告或分析 SDK。')
            this.privacySection('四、数据存储',
              '所有数据仅保存在应用沙盒目录内。您可以随时在系统设置中清除应用数据，或直接卸载应用来删除全部数据。')
            this.privacySection('五、权限说明',
              '本应用仅申请读写本地文件的必要权限，用于打开和管理您设备上的小说文件，不会访问与阅读无关的文件。')
            this.privacySection('六、免责声明',
              '请您通过合法渠道获取小说文件，尊重作者版权。因使用非合法来源文件产生的一切责任由用户自行承担。')
          }
        }
        .width('100%')
        .height(360)
        .scrollBar(BarState.Auto)
        .margin({ bottom: 20 })

        Row({ space: 12 }) {
          Button('关闭')
            .fontSize(16)
            .fontColor($r('app.color.text_primary'))
            .backgroundColor($r('app.color.group_bg_normal'))
            .borderRadius(22)
            .height(44)
            .layoutWeight(1)
            .onClick(() => { this.showPrivacy = false; })
          Button('我已了解')
            .fontSize(16)
            .fontColor(Color.White)
            .backgroundColor($r('app.color.primary_color'))
            .borderRadius(22)
            .height(44)
            .layoutWeight(1)
            .onClick(() => { this.showPrivacy = false; })
        }
        .width('100%')
      }
      .width('88%')
      .padding({ top: 26, bottom: 22, left: 22, right: 22 })
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius(18)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  privacySection(title: string, content: string) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      Text(content)
        .fontSize(14)
        .fontColor($r('app.color.text_secondary'))
        .lineHeight(22)
        .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
  }
}
