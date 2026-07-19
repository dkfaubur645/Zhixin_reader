import { BookGroup, createGroup } from '../model/BookGroup';
import { BookInfo } from '../model/BookInfo';
import { PreferencesService } from './PreferencesService';
import { Logger } from '../utils/Logger';

/**
 * 书架分组管理服务
 */
export class BookShelfService {
  private static readonly TAG = 'BookShelfService';

  /**
   * 获取所有分组
   */
  static async listGroups(): Promise<BookGroup[]> {
    const groups = await PreferencesService.getInstance().getGroups();
    return groups.sort((a: BookGroup, b: BookGroup) => a.sortIndex - b.sortIndex);
  }

  /**
   * 创建分组
   */
  static async createGroup(name: string): Promise<BookGroup> {
    const groups = await BookShelfService.listGroups();
    const sortIndex = groups.length;
    const group = createGroup(name, sortIndex);
    groups.push(group);
    await PreferencesService.getInstance().saveGroups(groups);
    Logger.info(BookShelfService.TAG, `created group: ${name}, id=${group.id}`);
    return group;
  }

  /**
   * 重命名分组
   */
  static async renameGroup(groupId: string, newName: string): Promise<void> {
    const groups = await BookShelfService.listGroups();
    const idx = groups.findIndex((g: BookGroup) => g.id === groupId);
    if (idx >= 0) {
      groups[idx].name = newName;
      await PreferencesService.getInstance().saveGroups(groups);
    }
  }

  /**
   * 删除分组（书本回落到未分组）
   */
  static async deleteGroup(groupId: string): Promise<void> {
    const groups = await BookShelfService.listGroups();
    const idx = groups.findIndex((g: BookGroup) => g.id === groupId);
    if (idx < 0) return;
    groups.splice(idx, 1);
    // 重新计算 sortIndex
    for (let i = 0; i < groups.length; i++) {
      groups[i].sortIndex = i;
    }
    await PreferencesService.getInstance().saveGroups(groups);

    // 把该分组下的书移到未分组
    const books = await PreferencesService.getInstance().getAllBooks();
    for (const b of books) {
      if (b.groupId === groupId) {
        b.groupId = undefined;
      }
    }
    await PreferencesService.getInstance().saveAllBooks(books);
  }

  /**
   * 获取某分组下的书
   */
  static async listBooksInGroup(groupId: string): Promise<BookInfo[]> {
    const all = await PreferencesService.getInstance().getAllBooks();
    const inShelf = all.filter((b: BookInfo) => b.inShelf);
    let result: BookInfo[];
    if (groupId === 'all') result = inShelf;
    else if (groupId === 'ungrouped') result = inShelf.filter((b: BookInfo) => !b.groupId);
    else result = inShelf.filter((b: BookInfo) => b.groupId === groupId);
    // 按 lastReadTime 降序排列（最近阅读的在前）
    return result.sort((a: BookInfo, b: BookInfo) => b.lastReadTime - a.lastReadTime);
  }
}
