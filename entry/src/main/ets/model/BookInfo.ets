/**
 * 书本信息实体
 */
export interface BookInfo {
  /** UUID */
  id: string;
  /** 书名（默认取文件名，可手动修改） */
  title: string;
  /** 作者（txt 无元信息，默认"未知作者"） */
  author: string;
  /** 沙盒内相对路径，如 books/xxxx.txt */
  filePath: string;
  /** 文件大小（字节） */
  fileSize: number;
  /** 编码：UTF-8 / GBK */
  encoding: string;
  /** 字符总数 */
  charCount: number;
  /** 章节数量 */
  chapterCount: number;
  /** 导入时间戳 */
  importTime: number;
  /** 最近阅读时间戳，0 表示从未阅读 */
  lastReadTime: number;
  /** 自动生成的封面色（用于书架占位封面） */
  coverColor: string;
  /** 是否已加入书架 */
  inShelf: boolean;
  /** 所属分组 ID，undefined 表示未分组 */
  groupId?: string;
  /**
   * 书本指纹：基于 title + charCount 计算的稳定 hash
   * 用于跨设备接续时识别"同一本书"（不同设备 bookId 不同，但指纹相同）
   * 旧书可能没有此字段，匹配时跳过
   */
  fingerprint?: string;
}

export function createEmptyBook(): BookInfo {
  return {
    id: '',
    title: '',
    author: '未知作者',
    filePath: '',
    fileSize: 0,
    encoding: 'UTF-8',
    charCount: 0,
    chapterCount: 0,
    importTime: 0,
    lastReadTime: 0,
    coverColor: '#FFB084',
    inShelf: false,
    fingerprint: ''
  };
}

/**
 * 计算书本指纹：基于 title + charCount 的稳定 hash
 * - 算法确定，所有设备用相同输入算出相同输出
 * - 加入 charCount 是因为可能存在同名不同字数的小说
 * - 采用 FNV-1a 32 位 hash，分布均匀、冲突率低
 *
 * @param title 书名（去除前后空白后参与计算）
 * @param charCount 字符总数
 * @returns 8 位十六进制字符串，例如 "a1b2c3d4"
 */
export function computeFingerprint(title: string, charCount: number): string {
  // 标准化：trim + 转小写，去除常见空白差异
  const normalizedTitle = (title ?? '').trim().toLowerCase();
  const input = `${normalizedTitle}|${charCount}`;
  // FNV-1a 32-bit
  let hash = 0x811c9dc5;
  for (let i = 0; i < input.length; i++) {
    hash ^= input.charCodeAt(i);
    // hash * 16777619 (FNV prime)，用 Math.imul 保证 32 位溢出
    hash = Math.imul(hash, 0x01000193);
  }
  // 转无符号 32 位 → 8 位 hex
  const unsigned = hash >>> 0;
  return unsigned.toString(16).padStart(8, '0');
}
