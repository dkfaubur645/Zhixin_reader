import { ChapterInfo } from '../model/ChapterInfo';
import { isChapterTitle, extractChapterTitle } from '../utils/ChapterRegex';
import { Logger } from '../utils/Logger';

export class ChapterParserService {
  private static readonly TAG = 'ChapterParserService';

  private static normalizeTitle(title: string): string {
    if (!title) return '';
    let result = '';
    for (let i = 0; i < title.length; i++) {
      const ch = title[i];
      const code = ch.charCodeAt(0);
      // 中文 CJK 统一汉字：0x4e00-0x9fa5
      // 英文大小写：0x41-0x5a, 0x61-0x7a
      // 数字：0x30-0x39
      if ((code >= 0x4e00 && code <= 0x9fa5) || (code >= 0x41 && code <= 0x5a) ||
        (code >= 0x61 && code <= 0x7a) || (code >= 0x30 && code <= 0x39)) {
        result += ch;
      }
    }
    return result;
  }

  static isDuplicateTitle(title1: string, title2: string): boolean {
    const n1 = ChapterParserService.normalizeTitle(title1);
    const n2 = ChapterParserService.normalizeTitle(title2);
    if (n1.length === 0 || n2.length === 0) return false;
    if (n1 === n2) return true;
    if (n1.includes(n2) || n2.includes(n1)) {
      const shorter = Math.min(n1.length, n2.length);
      const longer = Math.max(n1.length, n2.length);
      if (shorter >= 2 && longer <= shorter * 2.5) return true;
    }
    const maxCommonPrefix = (a: string, b: string): number => {
      let len = 0;
      while (len < a.length && len < b.length && a[len] === b[len]) len++;
      return len;
    };
    const prefix = maxCommonPrefix(n1, n2);
    if (prefix >= Math.min(n1.length, n2.length) * 0.7 && prefix >= 3) return true;
    return false;
  }

  private static betterTitle(title1: string, title2: string): string {
    const n1 = ChapterParserService.normalizeTitle(title1);
    const n2 = ChapterParserService.normalizeTitle(title2);
    if (n1.includes(n2) && n1.length > n2.length) return title1;
    if (n2.includes(n1) && n2.length > n1.length) return title2;
    const hasSpace1 = /\s/.test(title1);
    const hasSpace2 = /\s/.test(title2);
    if (hasSpace1 && !hasSpace2) return title1;
    if (!hasSpace1 && hasSpace2) return title2;
    return title1.length >= title2.length ? title1 : title2;
  }

  private static isDecorativeLine(trimmed: string): boolean {
    if (trimmed.length === 0) return true;
    if (/^[-=—_\s·•\.·。、]+$/.test(trimmed)) return true;
    if (/^[【\[\(（〔].*?[】\]\)）〕]\s*$/.test(trimmed) && trimmed.length <= 30) return true;
    if (/^(章节|更新时间|更新日期|字数|字数统计)/.test(trimmed) && trimmed.length <= 20) return true;
    return false;
  }

  /**
   * 高效解析章节：用 indexOf('\n') 遍历全文，只对短行（≤80字符）创建子字符串。
   * 避免对大文本做 split('\n') 产生几十万行数组。
   * 章节标题全量扫描（用于目录），章节内容按需读取（loadChapterContent + LRU 缓存）。
   */
  static parse(content: string): ChapterInfo[] {
    if (!content || content.length === 0) {
      return [];
    }

    const totalLen = content.length;

    // 第一遍：用 indexOf 遍历换行符，识别章节标题，记录每行偏移
    interface TitleHit {
      title: string;
      lineStart: number;
      lineEnd: number;
    }
    const titles: TitleHit[] = [];

    // 同时收集"有效行"信息，用于计算区间有效内容长度（用于过滤空章节）
    interface EffectiveLine {
      lineStart: number;
      lineEnd: number;
      effectiveLen: number;
    }
    const effectiveLines: EffectiveLine[] = [];

    let pos = 0;
    while (pos < totalLen) {
      const nl = content.indexOf('\n', pos);
      const lineEnd = nl < 0 ? totalLen : nl;
      const lineLen = lineEnd - pos;

      // 只对短行（≤80）做标题检测和有效内容统计
      if (lineLen > 0 && lineLen <= 80) {
        const line = content.substring(pos, lineEnd);
        const trimmed = line.trim();
        if (trimmed.length > 0) {
          // 标题检测
          if (isChapterTitle(trimmed)) {
            titles.push({
              title: extractChapterTitle(trimmed),
              lineStart: pos,
              lineEnd: nl < 0 ? totalLen : nl + 1
            });
          }
          // 有效内容统计
          if (!ChapterParserService.isDecorativeLine(trimmed)) {
            effectiveLines.push({
              lineStart: pos,
              lineEnd: nl < 0 ? totalLen : nl + 1,
              effectiveLen: trimmed.length
            });
          }
        }
      } else if (lineLen > 80) {
        // 长行一定是正文，记为有效内容
        const line = content.substring(pos, lineEnd);
        const trimmed = line.trim();
        if (trimmed.length > 0) {
          effectiveLines.push({
            lineStart: pos,
            lineEnd: nl < 0 ? totalLen : nl + 1,
            effectiveLen: trimmed.length
          });
        }
      }

      pos = nl < 0 ? totalLen : nl + 1;
    }

    if (titles.length === 0) {
      Logger.warn(ChapterParserService.TAG, 'no chapters detected, treating whole book as one chapter');
      return [{
        index: 0,
        title: '全文',
        startOffset: 0,
        endOffset: totalLen,
        charCount: totalLen
      }];
    }

    // 构建有效内容的前缀和，用于 O(log n) 计算区间有效内容长度
    const effPrefixSum: number[] = new Array(effectiveLines.length + 1);
    effPrefixSum[0] = 0;
    for (let i = 0; i < effectiveLines.length; i++) {
      effPrefixSum[i + 1] = effPrefixSum[i] + effectiveLines[i].effectiveLen;
    }

    // 二分查找：找到第一个 lineStart >= target 的索引
    const binarySearch = (target: number): number => {
      let lo = 0;
      let hi = effectiveLines.length - 1;
      while (lo <= hi) {
        const mid = (lo + hi) >> 1;
        if (effectiveLines[mid].lineStart < target) {
          lo = mid + 1;
        } else {
          hi = mid - 1;
        }
      }
      return lo;
    };

    // 用前缀和快速计算区间有效内容长度
    const realContentBetween = (startOff: number, endOff: number): number => {
      if (startOff >= endOff) return 0;
      let startIdx = binarySearch(startOff);
      let endIdx = binarySearch(endOff);
      if (startIdx >= effectiveLines.length) return 0;
      if (endIdx >= effectiveLines.length) endIdx = effectiveLines.length - 1;
      // 累加 startIdx 到 endIdx 之间的有效内容长度
      return effPrefixSum[endIdx + 1] - effPrefixSum[startIdx];
    };

    // 合并重复标题
    interface MergedChapter {
      title: string;
      contentStart: number;
      contentEnd: number;
    }
    const merged: MergedChapter[] = [];

    let i = 0;
    while (i < titles.length) {
      let bestTitle = titles[i].title;
      let contentStart = titles[i].lineEnd;
      let j = i + 1;

      while (j < titles.length) {
        const gap = realContentBetween(contentStart, titles[j].lineStart);
        if (gap < 300 && ChapterParserService.isDuplicateTitle(bestTitle, titles[j].title)) {
          bestTitle = ChapterParserService.betterTitle(bestTitle, titles[j].title);
          contentStart = titles[j].lineEnd;
          j++;
        } else {
          break;
        }
      }

      const nextTitleStart = j < titles.length ? titles[j].lineStart : totalLen;
      merged.push({
        title: bestTitle,
        contentStart: contentStart,
        contentEnd: nextTitleStart
      });
      i = j;
    }

    // 过滤空章节
    const rawChapters: ChapterInfo[] = [];
    for (let k = 0; k < merged.length; k++) {
      const m = merged[k];
      rawChapters.push({
        index: k,
        title: m.title,
        startOffset: m.contentStart,
        endOffset: m.contentEnd,
        charCount: m.contentEnd - m.contentStart
      });
    }

    const chapters: ChapterInfo[] = [];
    for (let k = 0; k < rawChapters.length; k++) {
      const ch = rawChapters[k];
      const rc = realContentBetween(ch.startOffset, ch.endOffset);
      if (rc < 20) {
        if (chapters.length > 0) {
          const prev = chapters[chapters.length - 1];
          prev.endOffset = ch.endOffset;
          prev.charCount = prev.endOffset - prev.startOffset;
        } else if (k + 1 < rawChapters.length) {
          continue;
        } else {
          ch.index = chapters.length;
          chapters.push(ch);
        }
      } else {
        ch.index = chapters.length;
        chapters.push(ch);
      }
    }

    for (let k = 0; k < chapters.length; k++) {
      chapters[k].index = k;
    }

    return chapters;
  }
}
