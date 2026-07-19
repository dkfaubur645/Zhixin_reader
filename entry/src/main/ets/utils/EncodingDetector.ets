import util from '@ohos.util';
import { Logger } from './Logger';

/**
 * 编码检测器
 *
 * 检测顺序：
 * 1. BOM 检测（UTF-8 BOM、UTF-16 LE/BE BOM）
 * 2. UTF-8 严格校验（按 UTF-8 编码规则逐字节验证）
 * 3. GBK 兜底（默认中文小说常见编码）
 */
export class EncodingDetector {
  private static readonly TAG = 'EncodingDetector';

  /**
   * 检测字节流的文本编码
   */
  static detect(bytes: Uint8Array): string {
    // 1. BOM 检测
    if (bytes.length >= 3 && bytes[0] === 0xEF && bytes[1] === 0xBB && bytes[2] === 0xBF) {
      return 'UTF-8';
    }
    if (bytes.length >= 2 && bytes[0] === 0xFF && bytes[1] === 0xFE) {
      return 'UTF-16LE';
    }
    if (bytes.length >= 2 && bytes[0] === 0xFE && bytes[1] === 0xFF) {
      return 'UTF-16BE';
    }

    // 2. UTF-8 严格校验
    if (EncodingDetector.isValidUtf8(bytes)) {
      return 'UTF-8';
    }

    // 3. 默认 GBK
    return 'GBK';
  }

  /**
   * 严格 UTF-8 校验：所有字节必须符合 UTF-8 编码规则
   */
  private static isValidUtf8(bytes: Uint8Array): boolean {
    let i = 0;
    const len = bytes.length;
    // 限制检查前 64KB，避免大文件性能问题
    const checkLen = Math.min(len, 65536);
    while (i < checkLen) {
      const b = bytes[i];
      if (b < 0x80) {
        // ASCII
        i++;
      } else if ((b & 0xE0) === 0xC0) {
        // 2 字节
        if (i + 1 >= checkLen) return false;
        if ((bytes[i + 1] & 0xC0) !== 0x80) return false;
        i += 2;
      } else if ((b & 0xF0) === 0xE0) {
        // 3 字节
        if (i + 2 >= checkLen) return false;
        if ((bytes[i + 1] & 0xC0) !== 0x80) return false;
        if ((bytes[i + 2] & 0xC0) !== 0x80) return false;
        i += 3;
      } else if ((b & 0xF8) === 0xF0) {
        // 4 字节
        if (i + 3 >= checkLen) return false;
        if ((bytes[i + 1] & 0xC0) !== 0x80) return false;
        if ((bytes[i + 2] & 0xC0) !== 0x80) return false;
        if ((bytes[i + 3] & 0xC0) !== 0x80) return false;
        i += 4;
      } else {
        // 非法 UTF-8 起始字节
        return false;
      }
    }
    return true;
  }

  /**
   * 解码（按编码名称）
   */
  static decode(bytes: Uint8Array, encoding: string): string {
    try {
      const enc = encoding.toUpperCase().replace('-', '');
      let encName = 'utf-8';
      if (enc === 'GBK' || enc === 'GB2312') {
        encName = 'gbk';
      } else if (enc === 'UTF16LE') {
        encName = 'utf-16le';
      } else if (enc === 'UTF16BE') {
        encName = 'utf-16be';
      }
      const decoder = util.TextDecoder.create(encName);
      // 跳过 BOM
      let start = 0;
      if (bytes.length >= 3 && bytes[0] === 0xEF && bytes[1] === 0xBB && bytes[2] === 0xBF) {
        start = 3;
      } else if (bytes.length >= 2 &&
        ((bytes[0] === 0xFF && bytes[1] === 0xFE) || (bytes[0] === 0xFE && bytes[1] === 0xFF))) {
        start = 2;
      }
      const slice = start === 0 ? bytes : bytes.subarray(start);
      return decoder.decodeWithStream(slice);
    } catch (e) {
      Logger.warn(EncodingDetector.TAG, 'decode failed, fallback utf-8: %{public}s', JSON.stringify(e));
      const decoder = util.TextDecoder.create('utf-8');
      return decoder.decodeWithStream(bytes);
    }
  }
}
