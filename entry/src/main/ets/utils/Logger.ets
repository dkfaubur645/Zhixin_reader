import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0001;
const TAG = 'ZhiXin';

/**
 * 日志工具：统一封装 hilog
 */
export class Logger {
  static info(msg: string, ...args: Object[]): void {
    hilog.info(DOMAIN, TAG, msg, ...args);
  }

  static warn(msg: string, ...args: Object[]): void {
    hilog.warn(DOMAIN, TAG, msg, ...args);
  }

  static error(msg: string, ...args: Object[]): void {
    hilog.error(DOMAIN, TAG, msg, ...args);
  }
}
