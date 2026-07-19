import { router } from '@kit.ArkUI';
import { window } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { PreferencesService } from '../service/PreferencesService';
import { ReaderSettings, FontFamily, getDefaultReaderSettings } from '../model/ReaderSettings';
import { BgTheme, FlipMode, BG_THEME_LIST, getThemeColors, vpToLengthMetrics } from '../utils/ThemeUtils';

/**
 * 阅读设置页
 *
 * 字号 / 行距 / 字体 / 背景主题（含自定义）/ 翻页模式 / 夜间模式 / 段落空行 / 边距 / 亮度
 * 所有设置实时保存到 PreferencesService，与 ReaderPage 设置面板完全同步
 */
@Entry
@Component
struct SettingsPage {
  @State settings: ReaderSettings = getDefaultReaderSettings();
  // 自定义背景色选择器
  @State showCustomColorPicker: boolean = false;
  @State customColorR: number = 232;
  @State customColorG: number = 216;
  @State customColorB: number = 184;
  // 底部导航条高度（来自 EntryAbility）
  @StorageProp('navigationBarHeight') navBarHeight: number = 0;
  private ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
  private win: window.Window | null = null;

  async aboutToAppear() {
    this.settings = await PreferencesService.getInstance().getReaderSettings();
    try {
      this.win = await window.getLastWindow(this.ctx);
    } catch (e) {
      // 忽略
    }
  }

  private async saveSettings(): Promise<void> {
    await PreferencesService.getInstance().saveReaderSettings(this.settings);
  }

  private async setBrightness(val: number): Promise<void> {
    this.settings.brightness = val;
    if (this.win) {
      try {
        await this.win.setWindowBrightness(val);
      } catch (e) {
        // 忽略
      }
    }
    await this.saveSettings();
  }

  /** 局部更新 settings 字段并触发重渲染 */
  private updateSettings(patch: Partial<ReaderSettings>): void {
    this.settings = {
      fontSize: patch.fontSize ?? this.settings.fontSize,
      lineSpacing: patch.lineSpacing ?? this.settings.lineSpacing,
      bgTheme: patch.bgTheme ?? this.settings.bgTheme,
      flipMode: patch.flipMode ?? this.settings.flipMode,
      nightMode: patch.nightMode ?? this.settings.nightMode,
      brightness: patch.brightness ?? this.settings.brightness,
      fontFamily: patch.fontFamily ?? this.settings.fontFamily,
      paraSpacing: patch.paraSpacing ?? this.settings.paraSpacing,
      sideMargin: patch.sideMargin ?? this.settings.sideMargin,
      customBgColor: patch.customBgColor ?? this.settings.customBgColor
    };
  }

  /**
   * 根据背景色亮度自动计算文字颜色（与 ReaderPage 保持一致）
   */
  private autoTextColorForBg(bgHex: string): string {
    const hex = bgHex.replace('#', '');
    if (hex.length < 6) return '#333333';
    const r = parseInt(hex.substring(0, 2), 16) / 255;
    const g = parseInt(hex.substring(2, 4), 16) / 255;
    const b = parseInt(hex.substring(4, 6), 16) / 255;
    const luminance = 0.299 * r + 0.587 * g + 0.114 * b;
    return luminance > 0.5 ? '#333333' : '#D0D0D0';
  }

  /** 当前背景色（含 CUSTOM 自定义） */
  private effectiveBgColor(): ResourceColor {
    if (this.settings.nightMode) {
      return $r('app.color.reader_bg_night');
    }
    if (this.settings.bgTheme === BgTheme.CUSTOM) {
      return this.settings.customBgColor;
    }
    return getThemeColors(this.settings.bgTheme).background;
  }

  private effectiveTextColor(): ResourceColor {
    if (this.settings.nightMode) {
      return $r('app.color.reader_text_night');
    }
    if (this.settings.bgTheme === BgTheme.CUSTOM) {
      return this.autoTextColorForBg(this.settings.customBgColor);
    }
    return getThemeColors(this.settings.bgTheme).textColor;
  }

  private fontValue(): string {
    switch (this.settings.fontFamily) {
      case FontFamily.HEITI: return 'sans-serif';
      case FontFamily.SONGTI: return 'serif';
      case FontFamily.KAITI: return 'cursive';
      case FontFamily.MONO: return 'monospace';
      default: return 'HarmonyOS Sans';
    }
  }

  private customColorHex(): string {
    const toHex = (n: number): string => {
      const clamped = Math.max(0, Math.min(255, Math.round(n)));
      const s = clamped.toString(16);
      return s.length < 2 ? '0' + s : s;
    };
    return `#${toHex(this.customColorR)}${toHex(this.customColorG)}${toHex(this.customColorB)}`;
  }

  private static readonly CUSTOM_COLOR_PRESETS: string[] = [
    '#F5EFDC', '#F0E6C8', '#CCE8CF', '#D8C8B6',
    '#E8D8B8', '#D4E6F1', '#F5E6E6', '#E8E8F5',
    '#2C2C2C', '#1A1A1A'
  ];

  build() {
    Stack() {
      Scroll() {
        Column() {
          // 标题栏
          Row() {
            Text('‹')
              .fontSize(28)
              .fontColor($r('app.color.text_primary'))
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .onClick(() => router.back())
            Text($r('app.string.reader_settings'))
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)
              .margin({ left: 8 })
          }
          .width('100%')
          .padding({ top: 44, bottom: 8, left: 4, right: 16 })

          // 字号
          this.sectionTitle($r('app.string.reader_font_size'))
          Row() {
            Slider({
              value: this.settings.fontSize,
              min: 14,
              max: 32,
              step: 1,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .onChange((val: number, mode: SliderChangeMode) => {
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.updateSettings({ fontSize: Math.floor(val) });
                  this.saveSettings();
                }
              })
            Text(`${this.settings.fontSize}`)
              .fontSize(16)
              .fontColor($r('app.color.text_primary'))
              .width(40)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })

          // 预览
          Text('预览：这是一段示例文字，用于展示字号效果。')
            .fontSize(this.settings.fontSize)
            .lineSpacing(vpToLengthMetrics(this.settings.fontSize * (this.settings.lineSpacing - 1)))
            .fontColor(this.effectiveTextColor())
            .fontFamily(this.fontValue())
            .width('100%')
            .padding({ left: 20, right: 20, top: 12, bottom: 12 })
            .backgroundColor(this.effectiveBgColor())
            .borderRadius(8)

          // 行距
          this.sectionTitle($r('app.string.reader_line_spacing'))
          Row() {
            Slider({
              value: this.settings.lineSpacing,
              min: 1.2,
              max: 2.5,
              step: 0.1,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .onChange((val: number, mode: SliderChangeMode) => {
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.updateSettings({ lineSpacing: Math.round(val * 10) / 10 });
                  this.saveSettings();
                }
              })
            Text(`${this.settings.lineSpacing.toFixed(1)}`)
              .fontSize(16)
              .fontColor($r('app.color.text_primary'))
              .width(40)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })

          // 字体
          this.sectionTitle('字体')
          Row() {
            this.fontBtn('系统', FontFamily.SYSTEM)
            this.fontBtn('黑体', FontFamily.HEITI)
            this.fontBtn('宋体', FontFamily.SONGTI)
            this.fontBtn('楷体', FontFamily.KAITI)
            this.fontBtn('等宽', FontFamily.MONO)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 4, bottom: 8 })
          .justifyContent(FlexAlign.SpaceAround)

          // 背景主题
          this.sectionTitle($r('app.string.reader_bg_theme'))
          Row() {
            ForEach(BG_THEME_LIST, (theme: BgTheme) => {
              this.themeColorItem(theme)
            }, (theme: BgTheme) => theme)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })
          .justifyContent(FlexAlign.SpaceAround)

          // 翻页模式
          this.sectionTitle($r('app.string.reader_flip_mode'))
          Row() {
            this.flipModeBtn(FlipMode.SLIDE, $r('app.string.reader_flip_slide'))
            this.flipModeBtn(FlipMode.SIMULATION, $r('app.string.reader_flip_simulation'))
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })
          .justifyContent(FlexAlign.SpaceAround)

          // 夜间模式
          this.sectionTitle($r('app.string.reader_night_mode'))
          Row() {
            Text($r('app.string.reader_night_mode'))
              .fontSize(16)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.settings.nightMode })
              .onChange((isOn: boolean) => {
                this.updateSettings({ nightMode: isOn });
                this.saveSettings();
              })
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })

          // 段落间空行
          this.sectionTitle('段落间空行')
          Row() {
            Text('段落间空行')
              .fontSize(16)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.settings.paraSpacing })
              .onChange((isOn: boolean) => {
                this.updateSettings({ paraSpacing: isOn });
                this.saveSettings();
              })
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })

          // 左右边距
          this.sectionTitle('左右边距')
          Row() {
            Slider({
              value: this.settings.sideMargin,
              min: 16,
              max: 48,
              step: 2,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .onChange((val: number, mode: SliderChangeMode) => {
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.updateSettings({ sideMargin: Math.round(val) });
                  this.saveSettings();
                }
              })
            Text(`${this.settings.sideMargin}`)
              .fontSize(16)
              .fontColor($r('app.color.text_primary'))
              .width(40)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })

          // 亮度
          this.sectionTitle($r('app.string.reader_brightness'))
          Row() {
            Slider({
              value: this.settings.brightness,
              min: 0.1,
              max: 1.0,
              step: 0.1,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .onChange((val: number, mode: SliderChangeMode) => {
                if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.setBrightness(Math.round(val * 10) / 10);
                }
              })
            Text(`${Math.round(this.settings.brightness * 100)}%`)
              .fontSize(16)
              .fontColor($r('app.color.text_primary'))
              .width(48)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 8, bottom: 8 })
        }
        .width('100%')
        .padding({ bottom: 60 })
      }
      .scrollBar(BarState.Off)
      .layoutWeight(1)
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.app_bg'))

      // 自定义颜色选择器覆盖层
      if (this.showCustomColorPicker) {
        this.customColorPicker()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.app_bg'))
  }

  @Builder
  sectionTitle(title: ResourceStr) {
    Text(title)
      .fontSize(14)
      .fontColor($r('app.color.text_secondary'))
      .fontWeight(FontWeight.Medium)
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 4 })
  }

  @Builder
  fontBtn(label: string, font: FontFamily) {
    Text(label)
      .fontSize(14)
      .fontColor(this.settings.fontFamily === font
        ? Color.White : $r('app.color.text_primary'))
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .borderRadius(16)
      .backgroundColor(this.settings.fontFamily === font
        ? $r('app.color.primary_color') : $r('app.color.group_bg_normal'))
      .onClick(() => {
        if (this.settings.fontFamily === font) return;
        this.updateSettings({ fontFamily: font });
        this.saveSettings();
      })
  }

  @Builder
  themeColorItem(theme: BgTheme) {
    Column() {
      if (theme === BgTheme.CUSTOM) {
        // 自定义背景色：显示当前 customBgColor，带 🎨 图标标识
        Stack() {
          Row()
            .width(44)
            .height(44)
            .borderRadius(22)
            .backgroundColor(this.settings.customBgColor)
          Text('🎨')
            .fontSize(14)
        }
        .width(44)
        .height(44)
        .border({ width: this.settings.bgTheme === BgTheme.CUSTOM ? 3 : 0.5,
          color: this.settings.bgTheme === BgTheme.CUSTOM
            ? $r('app.color.primary_color') : $r('app.color.divider_color') })
        .borderRadius(22)
      } else {
        Row()
          .width(44)
          .height(44)
          .borderRadius(22)
          .backgroundColor(getThemeColors(theme).background)
          .border({
            width: this.settings.bgTheme === theme ? 3 : 0.5,
            color: this.settings.bgTheme === theme
              ? $r('app.color.primary_color')
              : $r('app.color.divider_color')
          })
      }

      Text(this.themeLabel(theme))
        .fontSize(12)
        .fontColor(this.settings.bgTheme === theme
          ? $r('app.color.primary_color')
          : $r('app.color.text_tertiary'))
        .margin({ top: 4 })
    }
    .onClick(() => {
      if (theme === BgTheme.CUSTOM) {
        // 从当前 customBgColor 解析 RGB 初始化滑块，弹出选择器
        const hex = this.settings.customBgColor.replace('#', '');
        if (hex.length >= 6) {
          this.customColorR = parseInt(hex.substring(0, 2), 16);
          this.customColorG = parseInt(hex.substring(2, 4), 16);
          this.customColorB = parseInt(hex.substring(4, 6), 16);
        }
        if (this.settings.bgTheme !== BgTheme.CUSTOM) {
          this.updateSettings({ bgTheme: BgTheme.CUSTOM });
          this.saveSettings();
        }
        this.showCustomColorPicker = true;
      } else {
        this.updateSettings({ bgTheme: theme });
        this.saveSettings();
      }
    })
  }

  private themeLabel(theme: BgTheme): ResourceStr {
    switch (theme) {
      case BgTheme.YELLOW: return $r('app.string.reader_theme_yellow');
      case BgTheme.GREEN: return $r('app.string.reader_theme_green');
      case BgTheme.BROWN: return $r('app.string.reader_theme_brown');
      case BgTheme.CUSTOM: return $r('app.string.reader_theme_custom');
      case BgTheme.WHITE:
      default: return $r('app.string.reader_theme_white');
    }
  }

  @Builder
  flipModeBtn(mode: FlipMode, label: ResourceStr) {
    Text(label)
      .fontSize(14)
      .fontColor(this.settings.flipMode === mode
        ? Color.White
        : $r('app.color.text_primary'))
      .fontWeight(this.settings.flipMode === mode ? FontWeight.Bold : FontWeight.Regular)
      .padding({ left: 24, right: 24, top: 10, bottom: 10 })
      .borderRadius(20)
      .backgroundColor(this.settings.flipMode === mode
        ? $r('app.color.primary_color')
        : $r('app.color.item_bg'))
      .border({
        width: this.settings.flipMode === mode ? 0 : 0.5,
        color: $r('app.color.divider_color')
      })
      .onClick(() => {
        this.updateSettings({ flipMode: mode });
        this.saveSettings();
      })
  }

  @Builder
  customColorPicker() {
    Stack() {
      // 遮罩
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask_bg'))
        .onClick(() => { this.showCustomColorPicker = false; })

      // 底部卡片
      Column() {
        Text('自定义背景色')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 16, bottom: 12 })

        // 当前色预览
        Row({ space: 12 }) {
          Row()
            .width(48)
            .height(48)
            .borderRadius(24)
            .backgroundColor(this.customColorHex())
            .border({ width: 1, color: $r('app.color.divider_color') })
          Column({ space: 4 }) {
            Text(this.customColorHex().toUpperCase())
              .fontSize(14)
              .fontColor($r('app.color.text_primary'))
            Text(`R ${Math.round(this.customColorR)}  G ${Math.round(this.customColorG)}  B ${Math.round(this.customColorB)}`)
              .fontSize(11)
              .fontColor($r('app.color.text_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 12 })
        .justifyContent(FlexAlign.Center)

        // 预设色板
        Text('预设')
          .fontSize(13)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .padding({ left: 20, bottom: 8 })
        Flex({ wrap: FlexWrap.Wrap }) {
          ForEach(SettingsPage.CUSTOM_COLOR_PRESETS, (color: string) => {
            Row()
              .width(36)
              .height(36)
              .borderRadius(18)
              .backgroundColor(color)
              .border({ width: this.customColorHex().toUpperCase() === color.toUpperCase() ? 3 : 1,
                color: this.customColorHex().toUpperCase() === color.toUpperCase()
                  ? $r('app.color.primary_color') : $r('app.color.divider_color') })
              .margin(6)
              .onClick(() => {
                const hex = color.replace('#', '');
                this.customColorR = parseInt(hex.substring(0, 2), 16);
                this.customColorG = parseInt(hex.substring(2, 4), 16);
                this.customColorB = parseInt(hex.substring(4, 6), 16);
              })
          }, (color: string) => color)
        }
        .width('100%')
        .padding({ left: 14, right: 14, bottom: 12 })

        // RGB 滑块
        this.colorSliderRow('R', this.customColorR, (v: number) => { this.customColorR = v; }, '#FF6B6B')
        this.colorSliderRow('G', this.customColorG, (v: number) => { this.customColorG = v; }, '#6BFF6B')
        this.colorSliderRow('B', this.customColorB, (v: number) => { this.customColorB = v; }, '#6B6BFF')

        // 操作按钮
        Row({ space: 12 }) {
          Text('取消')
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .padding({ top: 12, bottom: 12 })
            .borderRadius(22)
            .backgroundColor($r('app.color.group_bg_normal'))
            .onClick(() => { this.showCustomColorPicker = false; })
          Text('应用')
            .fontSize(15)
            .fontColor(Color.White)
            .fontWeight(FontWeight.Bold)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .padding({ top: 12, bottom: 12 })
            .borderRadius(22)
            .backgroundColor($r('app.color.primary_color'))
            .onClick(() => {
              this.updateSettings({
                bgTheme: BgTheme.CUSTOM,
                customBgColor: this.customColorHex()
              });
              this.saveSettings();
              this.showCustomColorPicker = false;
            })
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 12, bottom: 20 + Math.max(28, this.navBarHeight) })
      }
      .width('100%')
      .backgroundColor($r('app.color.card_bg'))
      .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
      .borderRadius({ topLeft: 16, topRight: 16 })
      .position({ x: 0, y: '100%' })
      .translate({ y: '-100%' })
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    }
    .width('100%')
    .height('100%')
    .transition(TransitionEffect.OPACITY.animation({ duration: 250, curve: Curve.EaseOut }))
  }

  @Builder
  colorSliderRow(label: string, value: number, onChange: (v: number) => void, trackColor: ResourceColor) {
    Row({ space: 10 }) {
      Text(label)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .width(16)
      Slider({
        value: value,
        min: 0,
        max: 255,
        step: 1,
        style: SliderStyle.OutSet
      })
        .layoutWeight(1)
        .selectedColor(trackColor)
        .trackColor($r('app.color.divider_color'))
        .onChange((val: number, mode: SliderChangeMode) => {
          if (mode === SliderChangeMode.Moving || mode === SliderChangeMode.Click) {
            onChange(val);
          }
        })
      Text(`${Math.round(value)}`)
        .fontSize(13)
        .fontColor($r('app.color.text_primary'))
        .width(32)
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 4, bottom: 4 })
    .alignItems(VerticalAlign.Center)
  }
}
