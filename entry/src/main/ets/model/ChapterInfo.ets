/**
 * 章节信息实体
 */
export interface ChapterInfo {
  /** 0-based 章节序号 */
  index: number;
  /** 章节标题 */
  title: string;
  /** 起始字符偏移 */
  startOffset: number;
  /** 结束字符偏移（不含） */
  endOffset: number;
  /** 章节字符数 */
  charCount: number;
}
