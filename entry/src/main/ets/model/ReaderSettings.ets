import { BgTheme, FlipMode } from '../utils/ThemeUtils';

/**
 * 字体选项
 */
export enum FontFamily {
  /** 系统默认（HarmonyOS Sans） */
  SYSTEM = 'system',
  /** 黑体（无衬线） */
  HEITI = 'HeiTi',
  /** 宋体（衬线） */
  SONGTI = 'SongTi',
  /** 楷体（手写风格） */
  KAITI = 'KaiTi',
  /** 等宽字体 */
  MONO = 'Mono'
}

/**
 * 阅读器全局设置实体
 */
export interface ReaderSettings {
  /** 字号 14-32 */
  fontSize: number;
  /** 行距倍数 1.2-2.5 */
  lineSpacing: number;
  /** 背景主题 */
  bgTheme: BgTheme;
  /** 翻页方式 */
  flipMode: FlipMode;
  /** 夜间模式独立开关（覆盖 bgTheme） */
  nightMode: boolean;
  /** 亮度 0.1-1.0 */
  brightness: number;
  /** 字体 */
  fontFamily: FontFamily;
  /** 段落间空行开关 */
  paraSpacing: boolean;
  /** 左右页边距 16-48 */
  sideMargin: number;
  /** 自定义背景色（hex 字符串，如 '#E8D8B8'），bgTheme=CUSTOM 时生效 */
  customBgColor: string;
}

export function getDefaultReaderSettings(): ReaderSettings {
  return {
    fontSize: 18,
    lineSpacing: 1.8,
    bgTheme: BgTheme.WHITE,
    flipMode: FlipMode.SLIDE,
    nightMode: false,
    brightness: 1.0,
    fontFamily: FontFamily.SYSTEM,
    paraSpacing: true,
    sideMargin: 24,
    customBgColor: '#E8D8B8'
  };
}
