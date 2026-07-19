import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { BookInfo, computeFingerprint } from '../model/BookInfo';
import { FileUtils } from '../utils/FileUtils';
import { EncodingDetector } from '../utils/EncodingDetector';
import { ChapterParserService } from './ChapterParserService';
import { PreferencesService } from './PreferencesService';
import { Logger } from '../utils/Logger';

/**
 * 单本导入结果
 * - book：新导入或已存在的书本（失败时为 null）
 * - isExisting：true 表示书库中已存在该 fingerprint，本次未实际写入；false 表示新导入
 */
export interface ImportResult {
  book: BookInfo | null;
  isExisting: boolean;
}

/**
 * 批量导入汇总结果
 * - imported：新导入的书
 * - duplicates：已存在被跳过的书（保留原 bookId 供调用方使用）
 */
export interface BatchImportResult {
  imported: BookInfo[];
  duplicates: BookInfo[];
}

/**
 * 文件导入服务
 *
 * 流程：
 * 1. 通过 DocumentViewPicker 选择 txt 文件
 * 2. 读取字节并检测编码
 * 3. 解码为字符串
 * 4. 解析章节
 * 5. 复制文件到沙盒 books/
 * 6. 持久化到书库
 *
 * 去重：基于 fingerprint（title + charCount 的 FNV-1a hash）
 * - 跨设备导入同一本书 fingerprint 必然相同（确定性算法）
 * - 已存在则直接返回那本书，不再复制文件、不再添加到书库
 */
export class FileImportService {
  private static readonly TAG = 'FileImportService';

  /**
   * 拉起系统文件选择器
   * @returns 用户选择的文件 URI 数组，空数组表示取消
   */
  static async pickTxtFiles(): Promise<string[]> {
    try {
      const docPicker = new picker.DocumentViewPicker();
      const options = new picker.DocumentSelectOptions();
      options.maxSelectNumber = 20;
      options.fileSuffixFilters = ['.txt'];
      const uris = await docPicker.select(options);
      return uris ?? [];
    } catch (e) {
      Logger.error(FileImportService.TAG, 'pickTxtFiles failed: %{public}s', JSON.stringify(e));
      return [];
    }
  }

  /**
   * 通过 URI 导入单个文件到书库
   *
   * 去重策略（基于 fingerprint）：
   * - 导入前先用 title + charCount 计算 fingerprint
   * - 在书库中查找相同 fingerprint 的书
   * - 找到 → 直接返回已存在的书（isExisting=true），不再复制文件、不再添加到书库
   * - 找不到 → 走正常导入流程（isExisting=false）
   *
   * 这样保证：同一本书无论导入多少次，书库中只有一条记录、一份文件
   * 同时保证：跨设备导入同一本书，fingerprint 必然相同（确定性算法）
   *
   * @returns { book, isExisting }：book 为 null 表示导入失败
   */
  static async importByUri(ctx: common.UIAbilityContext, uri: string): Promise<ImportResult> {
    try {
      // 1. 读取字节
      const bytes = FileUtils.readBytesFromUri(uri);

      // 2. 检测编码
      const encoding = EncodingDetector.detect(bytes);
      Logger.info(FileImportService.TAG, `detected encoding: ${encoding}, size=${bytes.length}`);

      // 3. 解码
      const content = EncodingDetector.decode(bytes, encoding);

      // 4. 解析章节
      const chapters = ChapterParserService.parse(content);

      // 5. 提取书名（从 URI 中提取文件名，去掉扩展名）
      const fileName = FileUtils.extractFileNameFromUri(uri);
      const title = FileUtils.sanitizeTitle(fileName);

      // 6. 计算 fingerprint 并去重检查
      //    fingerprint = FNV-1a(title.trim().toLowerCase() + '|' + charCount)
      //    所有设备用相同输入算出相同输出，是跨设备接续识别"同一本书"的依据
      const fingerprint = computeFingerprint(title, content.length);
      const existingBooks = await PreferencesService.getInstance().getAllBooks();
      const existing = existingBooks.find((b: BookInfo): boolean => (b.fingerprint ?? '') === fingerprint);
      if (existing) {
        Logger.info(FileImportService.TAG,
          `book already imported, skip duplicate: title=%{public}s, existingId=%{public}s, fp=%{public}s`,
          title, existing.id, fingerprint);
        return { book: existing, isExisting: true };
      }

      // 7. 生成书本 ID 与目标路径
      const bookId = `b_${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
      const booksDir = FileUtils.ensureBooksDir(ctx);
      const destPath = `${booksDir}/${bookId}.txt`;

      // 8. 复制文件到沙盒
      FileUtils.writeBytes(destPath, bytes);

      // 9. 构造 BookInfo
      const book: BookInfo = {
        id: bookId,
        title: title,
        author: '未知作者',
        filePath: `books/${bookId}.txt`,
        fileSize: bytes.length,
        encoding: encoding,
        charCount: content.length,
        chapterCount: chapters.length,
        importTime: Date.now(),
        lastReadTime: 0,
        coverColor: FileUtils.generateCoverColor(title),
        inShelf: false,
        fingerprint: fingerprint
      };

      // 10. 写入书库
      existingBooks.push(book);
      await PreferencesService.getInstance().saveAllBooks(existingBooks);

      Logger.info(FileImportService.TAG,
        `imported: ${title}, chapters=${chapters.length}, fp=${fingerprint}`);
      return { book: book, isExisting: false };
    } catch (e) {
      Logger.error(FileImportService.TAG, 'importByUri failed: %{public}s', JSON.stringify(e));
      return { book: null, isExisting: false };
    }
  }

  /**
   * 批量导入
   * @returns { imported, duplicates }：imported 为新导入的书，duplicates 为已存在被跳过的书
   */
  static async importBatch(ctx: common.UIAbilityContext, uris: string[]): Promise<BatchImportResult> {
    const imported: BookInfo[] = [];
    const duplicates: BookInfo[] = [];
    for (const uri of uris) {
      const result = await FileImportService.importByUri(ctx, uri);
      if (result.book) {
        if (result.isExisting) {
          duplicates.push(result.book);
        } else {
          imported.push(result.book);
        }
      }
    }
    return { imported, duplicates };
  }
}
