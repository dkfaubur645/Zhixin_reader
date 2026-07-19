import dataPreferences from '@ohos.data.preferences';
import { common } from '@kit.AbilityKit';
import { BookInfo } from '../model/BookInfo';
import { BookGroup } from '../model/BookGroup';
import { ReaderSettings, getDefaultReaderSettings } from '../model/ReaderSettings';
import { ReadProgress, createEmptyProgress } from '../model/ReadProgress';
import { Logger } from '../utils/Logger';

const STORE_NAME = 'zhixin_store';
const KEY_BOOKS = 'books';
const KEY_GROUPS = 'groups';
const KEY_SETTINGS = 'reader_settings';
const KEY_PROGRESS_PREFIX = 'progress_';
const KEY_READ_STATS = 'read_stats';

/**
 * 阅读统计实体
 */
export interface ReadStats {
  totalMinutes: number;
  lastReadDate: number;
}

/**
 * 持久化服务：基于 @ohos.data.preferences 的单例封装
 */
export class PreferencesService {
  private static instance: PreferencesService | null = null;
  private prefs: dataPreferences.Preferences | null = null;
  private initPromise: Promise<void> | null = null;

  private constructor() {}

  static getInstance(): PreferencesService {
    if (!PreferencesService.instance) {
      PreferencesService.instance = new PreferencesService();
    }
    return PreferencesService.instance;
  }

  init(ctx: common.UIAbilityContext): Promise<void> {
    if (!this.initPromise) {
      this.initPromise = dataPreferences.getPreferences(ctx, STORE_NAME)
        .then((p: dataPreferences.Preferences) => {
          this.prefs = p;
          Logger.info('PreferencesService', 'preferences initialized');
        })
        .catch((e: Object) => {
          Logger.error('PreferencesService', 'init failed: %{public}s', JSON.stringify(e));
          throw new Error(`PreferencesService init failed: ${JSON.stringify(e)}`);
        });
    }
    return this.initPromise;
  }

  private async getPrefs(): Promise<dataPreferences.Preferences> {
    if (!this.prefs) {
      await this.initPromise;
    }
    return this.prefs!;
  }

  // ========== 书库 ==========
  async getAllBooks(): Promise<BookInfo[]> {
    const p = await this.getPrefs();
    const raw = await p.get(KEY_BOOKS, '[]');
    try {
      return JSON.parse(raw as string) as BookInfo[];
    } catch (e) {
      Logger.error('PreferencesService', 'parse books failed: %{public}s', JSON.stringify(e));
      return [];
    }
  }

  async saveAllBooks(books: BookInfo[]): Promise<void> {
    const p = await this.getPrefs();
    await p.put(KEY_BOOKS, JSON.stringify(books));
    await p.flush();
  }

  // ========== 分组 ==========
  async getGroups(): Promise<BookGroup[]> {
    const p = await this.getPrefs();
    const raw = await p.get(KEY_GROUPS, '[]');
    try {
      return JSON.parse(raw as string) as BookGroup[];
    } catch (e) {
      return [];
    }
  }

  async saveGroups(groups: BookGroup[]): Promise<void> {
    const p = await this.getPrefs();
    await p.put(KEY_GROUPS, JSON.stringify(groups));
    await p.flush();
  }

  // ========== 阅读设置 ==========
  async getReaderSettings(): Promise<ReaderSettings> {
    const p = await this.getPrefs();
    const raw = await p.get(KEY_SETTINGS, '');
    if (!raw || (raw as string).length === 0) {
      return getDefaultReaderSettings();
    }
    try {
      const saved = JSON.parse(raw as string) as ReaderSettings;
      const def = getDefaultReaderSettings();
      return {
        fontSize: saved.fontSize ?? def.fontSize,
        lineSpacing: saved.lineSpacing ?? def.lineSpacing,
        bgTheme: saved.bgTheme ?? def.bgTheme,
        flipMode: saved.flipMode ?? def.flipMode,
        nightMode: saved.nightMode ?? def.nightMode,
        brightness: saved.brightness ?? def.brightness,
        fontFamily: saved.fontFamily ?? def.fontFamily,
        paraSpacing: saved.paraSpacing ?? def.paraSpacing,
        sideMargin: saved.sideMargin ?? def.sideMargin,
        customBgColor: saved.customBgColor ?? def.customBgColor
      };
    } catch (e) {
      return getDefaultReaderSettings();
    }
  }

  async saveReaderSettings(settings: ReaderSettings): Promise<void> {
    const p = await this.getPrefs();
    await p.put(KEY_SETTINGS, JSON.stringify(settings));
    await p.flush();
  }

  // ========== 阅读进度 ==========
  async getProgress(bookId: string): Promise<ReadProgress> {
    const p = await this.getPrefs();
    const raw = await p.get(KEY_PROGRESS_PREFIX + bookId, '');
    if (!raw || (raw as string).length === 0) {
      return createEmptyProgress(bookId);
    }
    try {
      return JSON.parse(raw as string) as ReadProgress;
    } catch (e) {
      return createEmptyProgress(bookId);
    }
  }

  async saveProgress(progress: ReadProgress): Promise<void> {
    const p = await this.getPrefs();
    await p.put(KEY_PROGRESS_PREFIX + progress.bookId, JSON.stringify(progress));
    await p.flush();
  }

  // ========== 阅读统计 ==========
  async addReadingMinutes(minutes: number): Promise<number> {
    const p = await this.getPrefs();
    const stats = await this.getReadStats();
    stats.totalMinutes += minutes;
    stats.lastReadDate = Date.now();
    await p.put(KEY_READ_STATS, JSON.stringify(stats));
    await p.flush();
    return stats.totalMinutes;
  }

  async getReadStats(): Promise<ReadStats> {
    const p = await this.getPrefs();
    const raw = await p.get(KEY_READ_STATS, '');
    if (!raw || (raw as string).length === 0) {
      const empty: ReadStats = { totalMinutes: 0, lastReadDate: 0 };
      return empty;
    }
    try {
      return JSON.parse(raw as string) as ReadStats;
    } catch (e) {
      const empty: ReadStats = { totalMinutes: 0, lastReadDate: 0 };
      return empty;
    }
  }
}
