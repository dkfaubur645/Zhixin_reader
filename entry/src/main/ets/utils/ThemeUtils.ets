/**
 * 主题工具：阅读背景主题枚举与色值映射
 */
import { LengthUnit } from '@kit.ArkUI';

export enum BgTheme {
  WHITE = 'white',
  YELLOW = 'yellow',
  GREEN = 'green',
  BROWN = 'brown',
  CUSTOM = 'custom',
  NIGHT = 'night'
}

export enum FlipMode {
  SLIDE = 'slide',
  SIMULATION = 'simulation'
}

export interface ThemeColors {
  background: ResourceStr;
  textColor: ResourceStr;
}

/**
 * 获取主题对应的背景色与文字色资源
 */
export function getThemeColors(theme: BgTheme): ThemeColors {
  switch (theme) {
    case BgTheme.YELLOW:
      return {
        background: $r('app.color.reader_bg_yellow'),
        textColor: $r('app.color.reader_text_yellow')
      };
    case BgTheme.GREEN:
      return {
        background: $r('app.color.reader_bg_green'),
        textColor: $r('app.color.reader_text_green')
      };
    case BgTheme.BROWN:
      return {
        background: $r('app.color.reader_bg_brown'),
        textColor: $r('app.color.reader_text_brown')
      };
    case BgTheme.NIGHT:
      return {
        background: $r('app.color.reader_bg_night'),
        textColor: $r('app.color.reader_text_night')
      };
    case BgTheme.WHITE:
    default:
      return {
        background: $r('app.color.reader_bg_white'),
        textColor: $r('app.color.reader_text_normal')
      };
  }
}

/**
 * 所有可选背景主题（不含夜间，夜间独立开关）
 * 最后一个 CUSTOM 为自定义背景色，由 ReaderPage 弹出颜色选择器设置
 */
export const BG_THEME_LIST: BgTheme[] = [
  BgTheme.WHITE,
  BgTheme.YELLOW,
  BgTheme.GREEN,
  BgTheme.BROWN,
  BgTheme.CUSTOM
];

/**
 * 将 number 转为 LengthMetrics（VP 单位）
 * 用于 lineSpacing 等只接受 LengthMetrics 的 API
 */
export function vpToLengthMetrics(value: number): LengthMetrics {
  return {
    unit: LengthUnit.VP,
    value: value
  };
}
