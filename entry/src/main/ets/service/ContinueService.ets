import { Want, common } from '@kit.AbilityKit';
import { Logger } from '../utils/Logger';
import { BookInfo, computeFingerprint } from '../model/BookInfo';
import { BookLibraryService } from './BookLibraryService';

/**
 * 接续上下文实体
 */
export interface ContinueContext {
  /** 源端 bookId（仅作参考，目的端不直接使用） */
  bookId: string;
  /** 书本指纹：用于在目的端书库中匹配"同一本书" */
  fingerprint: string;
  /** 章节索引（接续时定位到该章） */
  chapterIndex: number;
  /** 滚动位置（保留字段，目前未实际使用） */
  scrollY: number;
  /** 源端书名（兜底匹配用） */
  sourceTitle: string;
  /** 源端字数（兜底匹配用） */
  sourceCharCount: number;
}

/**
 * 跨设备流转服务（基于应用接续 API + 书本指纹匹配）
 *
 * 接续策略：
 * - 不传输整本书内容（书文件可能数 MB，base64 后更大，传输不稳定）
 * - 改用"书名+字数"算固定指纹（FNV-1a 32-bit hash），所有设备算出的值相同
 * - 源端 onContinue → fillWantParam 把指纹 + 阅读进度填入 wantParam
 * - 目的端 restoreFromWant → 用指纹在本地书库匹配：
 *   - 找到 → 用本地 bookId 加载，进度按 chapterIndex 定位
 *   - 找不到 → 接续失败，ReaderPage 显示 errorView（提示先导入同名书）
 *
 * 这样设计的优点：
 * 1. wantParam 只传几十字节的指纹 + 几个数字，绝无大小问题
 * 2. 目的端不需要等待大文件解码，启动快
 * 3. 同名同字数才会匹配，避免误接续到不同版本
 */
export class ContinueService {
  private static TAG = 'ContinueService';
  private static readonly KEY_BOOK_ID = 'continueBookId';
  private static readonly KEY_FINGERPRINT = 'continueFingerprint';
  private static readonly KEY_CHAPTER = 'continueChapterIndex';
  private static readonly KEY_SCROLL = 'continueScrollY';
  private static readonly KEY_PENDING = 'continuePending';
  private static readonly KEY_SOURCE_TITLE = 'continueSourceTitle';
  private static readonly KEY_SOURCE_CHARCOUNT = 'continueSourceCharCount';
  // AppStorage 中缓存当前阅读书本的完整 BookInfo（onContinue 同步回调读取）
  private static readonly KEY_BOOK_META = 'continueBookMeta';
  // wantParam 中书本字段的 key
  private static readonly PARAM_BOOK_ID = 'bookId';
  private static readonly PARAM_FINGERPRINT = 'fingerprint';
  private static readonly PARAM_CHAPTER = 'chapterIndex';
  private static readonly PARAM_SCROLL = 'scrollY';
  private static readonly PARAM_SOURCE_TITLE = 'sourceTitle';
  private static readonly PARAM_SOURCE_CHARCOUNT = 'sourceCharCount';

  /**
   * ReaderPage 实时保存当前阅读上下文（供源端 onContinue 读取）
   */
  static saveContext(bookId: string, chapterIndex: number, scrollY: number): void {
    AppStorage.setOrCreate(ContinueService.KEY_BOOK_ID, bookId);
    AppStorage.setOrCreate(ContinueService.KEY_CHAPTER, chapterIndex);
    AppStorage.setOrCreate(ContinueService.KEY_SCROLL, scrollY);
    // 同步把 fingerprint / sourceTitle / sourceCharCount 写入 AppStorage（从已缓存的 BookInfo 读取）
    const meta = ContinueService.peekBookMeta();
    if (meta && meta.id === bookId) {
      AppStorage.setOrCreate(ContinueService.KEY_FINGERPRINT, meta.fingerprint ?? '');
      AppStorage.setOrCreate(ContinueService.KEY_SOURCE_TITLE, meta.title ?? '');
      AppStorage.setOrCreate(ContinueService.KEY_SOURCE_CHARCOUNT, meta.charCount ?? 0);
    }
  }

  /**
   * ReaderPage 加载完书后同步写入 AppStorage（onContinue 同步回调需要立即拿到 BookInfo）
   * 如果传入 null，则清空缓存
   */
  static saveBookMeta(book: BookInfo | null): void {
    if (book) {
      AppStorage.setOrCreate(ContinueService.KEY_BOOK_META, JSON.stringify(book));
      AppStorage.setOrCreate(ContinueService.KEY_FINGERPRINT, book.fingerprint ?? '');
      AppStorage.setOrCreate(ContinueService.KEY_SOURCE_TITLE, book.title ?? '');
      AppStorage.setOrCreate(ContinueService.KEY_SOURCE_CHARCOUNT, book.charCount ?? 0);
    } else {
      AppStorage.setOrCreate(ContinueService.KEY_BOOK_META, '');
      AppStorage.setOrCreate(ContinueService.KEY_FINGERPRINT, '');
      AppStorage.setOrCreate(ContinueService.KEY_SOURCE_TITLE, '');
      AppStorage.setOrCreate(ContinueService.KEY_SOURCE_CHARCOUNT, 0);
    }
  }

  /**
   * ReaderPage 读取 AppStorage 中缓存的 BookInfo
   * 返回 null 表示无缓存
   */
  static peekBookMeta(): BookInfo | null {
    const metaJson = AppStorage.get<string>(ContinueService.KEY_BOOK_META) ?? '';
    if (metaJson.length === 0) return null;
    try {
      return JSON.parse(metaJson) as BookInfo;
    } catch (e) {
      return null;
    }
  }

  /**
   * 源端 onContinue 调用：把指纹 + 阅读进度填入 wantParam
   * 同步方法（onContinue 是同步回调，不能用 await）
   * 除 fingerprint 外，额外填入 sourceTitle + sourceCharCount 作为兜底匹配数据
   * （不同设备可能因编码/路径差异导致 charCount 算法结果不同，fingerprint 失效时用兜底）
   */
  static fillWantParam(ctx: common.UIAbilityContext, wantParam: Record<string, Object>): boolean {
    const bookId = AppStorage.get<string>(ContinueService.KEY_BOOK_ID);
    if (!bookId || bookId.length === 0) {
      Logger.warn(ContinueService.TAG, 'fillWantParam: no bookId in AppStorage');
      return false;
    }
    const fingerprint = AppStorage.get<string>(ContinueService.KEY_FINGERPRINT) ?? '';
    const sourceTitle = AppStorage.get<string>(ContinueService.KEY_SOURCE_TITLE) ?? '';
    const sourceCharCount = AppStorage.get<number>(ContinueService.KEY_SOURCE_CHARCOUNT) ?? 0;
    if (fingerprint.length === 0) {
      Logger.warn(ContinueService.TAG, 'fillWantParam: no fingerprint, bookId=%{public}s', bookId);
      // 旧书（导入时未算 fingerprint）也允许接续，目的端会用 title+charCount 兜底匹配
    }
    wantParam[ContinueService.PARAM_BOOK_ID] = bookId;
    wantParam[ContinueService.PARAM_FINGERPRINT] = fingerprint;
    wantParam[ContinueService.PARAM_SOURCE_TITLE] = sourceTitle;
    wantParam[ContinueService.PARAM_SOURCE_CHARCOUNT] = sourceCharCount;
    const chapter = AppStorage.get<number>(ContinueService.KEY_CHAPTER);
    wantParam[ContinueService.PARAM_CHAPTER] = chapter ?? 0;
    const scroll = AppStorage.get<number>(ContinueService.KEY_SCROLL);
    wantParam[ContinueService.PARAM_SCROLL] = scroll ?? 0;
    Logger.info(ContinueService.TAG, 'fillWantParam ok, bookId=%{public}s, fp=%{public}s, title=%{public}s, cc=%{public}s, chapter=%{public}s',
      bookId, fingerprint, sourceTitle, String(sourceCharCount), String(chapter ?? 0));
    return true;
  }

  /**
   * 目的端 onCreate/onNewWant 调用：从 want 读取接续上下文写入 AppStorage
   * 注意：此方法只做同步写入 AppStorage，不做书库查询（异步）
   * 真正的书库匹配在 ReaderPage.aboutToAppear 中执行（findLocalBookByFingerprint）
   */
  static restoreFromWant(ctx: common.UIAbilityContext, want: Want): boolean {
    const params = (want.parameters ?? {}) as Record<string, Object>;
    const rawBookId = params[ContinueService.PARAM_BOOK_ID];
    const bookId = typeof rawBookId === 'string' ? rawBookId
      : (rawBookId !== undefined && rawBookId !== null ? String(rawBookId) : '');
    const rawFingerprint = params[ContinueService.PARAM_FINGERPRINT];
    const fingerprint = typeof rawFingerprint === 'string' ? rawFingerprint
      : (rawFingerprint !== undefined && rawFingerprint !== null ? String(rawFingerprint) : '');
    const rawSourceTitle = params[ContinueService.PARAM_SOURCE_TITLE];
    const sourceTitle = typeof rawSourceTitle === 'string' ? rawSourceTitle
      : (rawSourceTitle !== undefined && rawSourceTitle !== null ? String(rawSourceTitle) : '');
    const rawSourceCharCount = params[ContinueService.PARAM_SOURCE_CHARCOUNT];
    const sourceCharCount = rawSourceCharCount === undefined || rawSourceCharCount === null
      ? 0 : Number(rawSourceCharCount);
    if (bookId && bookId.length > 0) {
      AppStorage.setOrCreate(ContinueService.KEY_BOOK_ID, bookId);
      AppStorage.setOrCreate(ContinueService.KEY_FINGERPRINT, fingerprint);
      AppStorage.setOrCreate(ContinueService.KEY_SOURCE_TITLE, sourceTitle);
      AppStorage.setOrCreate(ContinueService.KEY_SOURCE_CHARCOUNT, isNaN(sourceCharCount) ? 0 : sourceCharCount);
      const rawChapter = params[ContinueService.PARAM_CHAPTER];
      const chapterIdx = rawChapter === undefined || rawChapter === null ? 0 : Number(rawChapter);
      AppStorage.setOrCreate(ContinueService.KEY_CHAPTER, isNaN(chapterIdx) ? 0 : chapterIdx);
      const rawScroll = params[ContinueService.PARAM_SCROLL];
      const scrollY = rawScroll === undefined || rawScroll === null ? 0 : Number(rawScroll);
      AppStorage.setOrCreate(ContinueService.KEY_SCROLL, isNaN(scrollY) ? 0 : scrollY);
      AppStorage.setOrCreate(ContinueService.KEY_PENDING, true);
      Logger.info(ContinueService.TAG, 'restored bookId=%{public}s, fp=%{public}s, title=%{public}s, cc=%{public}s, chapter=%{public}s',
        bookId, fingerprint, sourceTitle, String(sourceCharCount), String(chapterIdx));
      return true;
    }
    return false;
  }

  /**
   * ReaderPage aboutToAppear 调用：消费待处理的接续上下文
   * 返回 null 表示无接续数据
   */
  static consumeContext(): ContinueContext | null {
    const pending = AppStorage.get<boolean>(ContinueService.KEY_PENDING);
    if (!pending) {
      return null;
    }
    const bookId = AppStorage.get<string>(ContinueService.KEY_BOOK_ID);
    if (!bookId) {
      return null;
    }
    AppStorage.setOrCreate(ContinueService.KEY_PENDING, false);
    return {
      bookId: bookId,
      fingerprint: AppStorage.get<string>(ContinueService.KEY_FINGERPRINT) ?? '',
      chapterIndex: AppStorage.get<number>(ContinueService.KEY_CHAPTER) ?? 0,
      scrollY: AppStorage.get<number>(ContinueService.KEY_SCROLL) ?? 0,
      sourceTitle: AppStorage.get<string>(ContinueService.KEY_SOURCE_TITLE) ?? '',
      sourceCharCount: AppStorage.get<number>(ContinueService.KEY_SOURCE_CHARCOUNT) ?? 0
    };
  }

  /**
   * 仅检测是否有待消费的接续上下文（不消费，不重置 pending）
   * 供 Index 在 aboutToAppear 中检测是否需要跳转 ReaderPage
   */
  static peekContext(): ContinueContext | null {
    const pending = AppStorage.get<boolean>(ContinueService.KEY_PENDING);
    if (!pending) {
      return null;
    }
    const bookId = AppStorage.get<string>(ContinueService.KEY_BOOK_ID);
    if (!bookId) {
      return null;
    }
    return {
      bookId: bookId,
      fingerprint: AppStorage.get<string>(ContinueService.KEY_FINGERPRINT) ?? '',
      chapterIndex: AppStorage.get<number>(ContinueService.KEY_CHAPTER) ?? 0,
      scrollY: AppStorage.get<number>(ContinueService.KEY_SCROLL) ?? 0,
      sourceTitle: AppStorage.get<string>(ContinueService.KEY_SOURCE_TITLE) ?? '',
      sourceCharCount: AppStorage.get<number>(ContinueService.KEY_SOURCE_CHARCOUNT) ?? 0
    };
  }

  /**
   * 清空 pending 标记（接续失败时调用，避免 Index 启动后又触发跳转 ReaderPage 形成循环）
   */
  static clearPending(): void {
    AppStorage.setOrCreate(ContinueService.KEY_PENDING, false);
  }

  /**
   * 在本地书库中查找与接续源端匹配的书（用于接续场景）
   *
   * 三层匹配策略：
   * 1. fingerprint 精确匹配（首选，所有设备算出的指纹应该一致）
   * 2. title + charCount 精确匹配（fingerprint 不一致时的兜底，例如老书没算 fingerprint）
   * 3. title 模糊匹配（仅当 charCount 也不一致时的最后兜底；要求本地只有一本同名书，避免误匹配同名不同版本）
   *
   * 同时为老书（fingerprint 字段为空）补算 fingerprint 并持久化，下次匹配直接走第一层。
   * 多本匹配时优先返回最近阅读的。
   *
   * @param ctx 接续上下文（含 fingerprint + sourceTitle + sourceCharCount）
   */
  static async findLocalBookByFingerprint(ctx: ContinueContext): Promise<BookInfo | null> {
    const fp = ctx.fingerprint ?? '';
    const srcTitle = (ctx.sourceTitle ?? '').trim().toLowerCase();
    const srcCharCount = ctx.sourceCharCount ?? 0;
    if (fp.length === 0 && srcTitle.length === 0) {
      Logger.warn(ContinueService.TAG, 'findLocalBook: both fingerprint and sourceTitle are empty');
      return null;
    }
    try {
      const books = await BookLibraryService.listAll();
      Logger.info(ContinueService.TAG, 'findLocalBook: localCount=%{public}d, srcFp=%{public}s, srcTitle=%{public}s, srcCc=%{public}s',
        books.length, fp, srcTitle, String(srcCharCount));

      // 第一层：fingerprint 精确匹配
      if (fp.length > 0) {
        const matched = books.filter((b: BookInfo): boolean => (b.fingerprint ?? '') === fp);
        if (matched.length > 0) {
          if (matched.length === 1) {
            Logger.info(ContinueService.TAG, 'findLocalBook: matched by fingerprint, id=%{public}s', matched[0].id);
            return matched[0];
          }
          matched.sort((a: BookInfo, b: BookInfo): number => b.lastReadTime - a.lastReadTime);
          Logger.info(ContinueService.TAG, 'findLocalBook: matched by fingerprint (multi), id=%{public}s', matched[0].id);
          return matched[0];
        }
        Logger.warn(ContinueService.TAG, 'findLocalBook: no fingerprint match, fallback to title+charCount');
      }

      // 第二层：title + charCount 精确匹配（防御性：当源端/目的端因编码差异算出不同 fp 时也能命中）
      // 同时为本地老书（无 fingerprint）补算
      if (srcTitle.length > 0 && srcCharCount > 0) {
        const expectedFp = computeFingerprint(srcTitle, srcCharCount);
        const matched = books.filter((b: BookInfo): boolean => {
          const localTitle = (b.title ?? '').trim().toLowerCase();
          if (localTitle !== srcTitle) return false;
          if (b.charCount !== srcCharCount) return false;
          // 命中：补算 fingerprint（如果本地没有）
          if (!b.fingerprint || b.fingerprint.length === 0) {
            b.fingerprint = expectedFp;
            BookLibraryService.update(b).catch((e: Object): void => {
              Logger.error(ContinueService.TAG, 'patch fingerprint failed: %{public}s', JSON.stringify(e));
            });
          }
          return true;
        });
        if (matched.length > 0) {
          if (matched.length === 1) {
            Logger.info(ContinueService.TAG, 'findLocalBook: matched by title+charCount, id=%{public}s', matched[0].id);
            return matched[0];
          }
          matched.sort((a: BookInfo, b: BookInfo): number => b.lastReadTime - a.lastReadTime);
          Logger.info(ContinueService.TAG, 'findLocalBook: matched by title+charCount (multi), id=%{public}s', matched[0].id);
          return matched[0];
        }
        Logger.warn(ContinueService.TAG, 'findLocalBook: no title+charCount match, fallback to title-only');
      }

      // 第三层：仅 title 匹配（charCount 也不一致时的最后兜底）
      // 要求本地只有一本同名书，避免误匹配同名不同版本
      if (srcTitle.length > 0) {
        const matched = books.filter((b: BookInfo): boolean => {
          const localTitle = (b.title ?? '').trim().toLowerCase();
          return localTitle === srcTitle;
        });
        if (matched.length === 1) {
          Logger.info(ContinueService.TAG, 'findLocalBook: matched by title-only (unique), id=%{public}s, localCc=%{public}s, srcCc=%{public}s',
            matched[0].id, String(matched[0].charCount), String(srcCharCount));
          // 补算 fingerprint（用本地书的真实 title + charCount，下次能走第一层）
          if (!matched[0].fingerprint || matched[0].fingerprint.length === 0) {
            matched[0].fingerprint = computeFingerprint(matched[0].title, matched[0].charCount);
            BookLibraryService.update(matched[0]).catch((e: Object): void => {
              Logger.error(ContinueService.TAG, 'patch fingerprint (title-only) failed: %{public}s', JSON.stringify(e));
            });
          }
          return matched[0];
        }
        if (matched.length > 1) {
          Logger.warn(ContinueService.TAG, 'findLocalBook: title-only match has %{public}d candidates, ambiguous, give up', matched.length);
        } else {
          Logger.warn(ContinueService.TAG, 'findLocalBook: no title-only match either');
        }
      }

      // 全部失败：输出本地所有书的 title+charCount 用于调试
      books.forEach((b: BookInfo): void => {
        Logger.info(ContinueService.TAG, 'local book: title=%{public}s, cc=%{public}s, fp=%{public}s',
          b.title, String(b.charCount), b.fingerprint ?? '');
      });
      return null;
    } catch (e) {
      Logger.error(ContinueService.TAG, 'findLocalBookByFingerprint failed: %{public}s', JSON.stringify(e));
      return null;
    }
  }
}
