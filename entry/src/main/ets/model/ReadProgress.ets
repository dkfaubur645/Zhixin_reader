/**
 * 阅读进度实体
 */
export interface ReadProgress {
  /** 书本 ID */
  bookId: string;
  /** 章节序号 0-based */
  chapterIndex: number;
  /** 章节内字符偏移 */
  charOffset: number;
  /** 滚动 Y 位置（用于精确恢复） */
  scrollY: number;
  /** 全书进度百分比 0-1 */
  percent: number;
  /** 更新时间戳 */
  updateTime: number;
}

export function createEmptyProgress(bookId: string): ReadProgress {
  return {
    bookId,
    chapterIndex: 0,
    charOffset: 0,
    scrollY: 0,
    percent: 0,
    updateTime: 0
  };
}
