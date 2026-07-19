import { common } from '@kit.AbilityKit';
import { router, promptAction } from '@kit.ArkUI';
import { BookInfo } from '../model/BookInfo';
import { FileImportService } from '../service/FileImportService';
import { BookLibraryService } from '../service/BookLibraryService';
import { ShareService } from '../service/ShareService';
import { BookCard } from '../components/BookCard';
import { EmptyState } from '../components/EmptyState';
import { Logger } from '../utils/Logger';
import { GridUtils } from '../utils/GridUtils';
import { display } from '@kit.ArkUI';

/**
 * 书库页
 *
 * 功能：
 * - 顶部沉浸光感搜索框（按书名/作者过滤），无标题行
 * - FAB 按钮拉起文件选择器导入 txt（支持单选/多选）
 * - 网格展示所有书库书本（新书排在最前/左上角，从搜索框下方左上角开始）
 * - 长按直接进入多选模式（底部导航条变为取消/全选/加入书架）
 * - 多选模式：加入书架/删除/全选
 * - 点击进入阅读器
 */
@Component
export struct LibraryPage {
  @State books: BookInfo[] = [];
  @State filteredBooks: BookInfo[] = [];
  @State searchText: string = '';
  @State selectedIds: Set<string> = new Set();
  @State isLoading: boolean = false;
  // 底部导航条高度（来自 EntryAbility），用于底部 TabBar 避让
  @StorageProp('navigationBarHeight') navBarHeight: number = 0;
  // 网格列数（根据屏宽自适应：手机 3 列，平板 5-6 列）
  @State gridColumns: number = GridUtils.calcColumns(
    px2vp(display.getDefaultDisplaySync().width) - 32
  );

  // 与 Index 共享的多选模式状态
  @Consume('libraryMultiSelect') isMultiSelectMode: boolean;
  @Consume('librarySelectedCount') selectedCount: number;
  // 动作触发器：1=全选 2=加入书架 3=取消 4=删除
  @Consume('libraryAction') @Watch('onActionChange') libraryAction: number;
  // Bug1修复：刷新触发器
  @Consume('refreshTrigger') @Watch('onRefreshTrigger') refreshTrigger: number;

  private ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;

  async aboutToAppear() {
    await this.refresh();
  }

  // Bug1修复：监听刷新触发器
  private onRefreshTrigger(): void {
    this.refresh();
  }

  // 响应 Index 底部操作栏的按钮点击
  private onActionChange(): void {
    if (this.libraryAction === 1) {
      this.selectAll();
    } else if (this.libraryAction === 2) {
      this.batchAddToShelf();
    } else if (this.libraryAction === 3) {
      this.exitMultiSelect();
    } else if (this.libraryAction === 4) {
      this.batchDelete();
    } else if (this.libraryAction === 5) {
      this.batchShare();
    }
    // 重置动作
    this.libraryAction = 0;
  }

  onPageShow() {
    this.refresh();
  }

  async refresh() {
    const all = await BookLibraryService.listAll();
    // 新书排在最前（左上角）
    this.books = all.sort((a: BookInfo, b: BookInfo) => b.importTime - a.importTime);
    this.applyFilter();
  }

  private applyFilter() {
    if (this.searchText.length === 0) {
      this.filteredBooks = this.books;
    } else {
      const lower = this.searchText.toLowerCase();
      this.filteredBooks = this.books.filter((b: BookInfo) => {
        return b.title.toLowerCase().includes(lower) || b.author.toLowerCase().includes(lower);
      });
    }
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        // 顶部沉浸光感搜索框（无标题行）
        this.headerView()

        // 内容区：Grid 自身可滚动，不需要外层 Scroll
        if (this.filteredBooks.length === 0) {
          EmptyState({
            title: this.searchText.length > 0 ? '未找到匹配书本' : '书库空空如也',
            desc: this.searchText.length > 0 ? '试试其他关键词' : '点击右下角按钮，从设备导入 TXT 小说'
          })
        } else {
          this.gridView()
        }
      }
      .width('100%')
      .height('100%')

      // FAB 导入按钮（非多选模式时显示）
      if (!this.isMultiSelectMode) {
        Column() {
          Text('+')
            .fontSize(28)
            .fontColor(Color.White)
            .fontWeight(FontWeight.Bold)
        }
        .width($r('app.float.fab_size'))
        .height($r('app.float.fab_size'))
        .borderRadius(28)
        .backgroundColor($r('app.color.fab_bg'))
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .shadow({ radius: 8, color: '#33000000', offsetX: 0, offsetY: 4 })
        .margin({ right: 20, bottom: 80 })
        .onClick(() => this.onImportClick())
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  headerView() {
    Column() {
      // 沉浸光感搜索框（直接在顶部，无标题行）
      Row() {
        Text('🔍')
          .fontSize(16)
          .fontColor($r('app.color.text_tertiary'))
          .margin({ right: 8 })
        TextInput({ placeholder: '搜索书名或作者', text: this.searchText })
          .fontSize(15)
          .backgroundColor(Color.Transparent)
          .layoutWeight(1)
          .onChange((val: string) => {
            this.searchText = val;
            this.applyFilter();
          })
        if (this.searchText.length > 0) {
          Text('✕')
            .fontSize(16)
            .fontColor($r('app.color.text_tertiary'))
            .padding({ left: 8, right: 4 })
            .onClick(() => {
              this.searchText = '';
              this.applyFilter();
            })
        }
      }
      .width('92%')
      .height(40)
      .borderRadius(20)
      .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
      .backgroundColor('#33FFFFFF')
      .padding({ left: 14, right: 14 })
      .alignItems(VerticalAlign.Center)
      .margin({ top: 52, bottom: 8 })
    }
    .width('100%')
  }

  @Builder
  gridView() {
    Grid() {
      ForEach(this.filteredBooks, (book: BookInfo) => {
        GridItem() {
          BookCard({
            book: book,
            isMultiSelectMode: this.isMultiSelectMode,
            isSelected: this.selectedIds.has(book.id),
            onBookClick: (b: BookInfo): void => this.onBookClick(b),
            onBookLongPress: (b: BookInfo): void => this.onBookLongPress(b)
          })
        }
      }, (book: BookInfo) => book.id)
    }
    .columnsTemplate(GridUtils.buildColumnsTemplate(this.gridColumns))
    .columnsGap('16vp')
    .rowsGap('20vp')
    .padding({ left: 16, right: 16, top: 4, bottom: 72 + Math.max(28, this.navBarHeight) })
    .width('100%')
    .layoutWeight(1)
    .onAreaChange((_old: Area, area: Area) => {
      // 屏幕旋转/折叠/分屏时重新计算列数
      const w = area.width as number;
      if (w > 0) {
        const newCols = GridUtils.calcColumns(w - 32);
        if (newCols !== this.gridColumns) {
          this.gridColumns = newCols;
        }
      }
    })
  }

  // ========== 交互逻辑 ==========

  private async onImportClick() {
    if (this.isLoading) return;
    this.isLoading = true;
    try {
      promptAction.showToast({ message: '请在文件选择器中选择一个或多个 TXT 文件' });
      const uris = await FileImportService.pickTxtFiles();
      if (uris.length === 0) {
        this.isLoading = false;
        return;
      }
      promptAction.showToast({ message: '正在导入...' });
      const result = await FileImportService.importBatch(this.ctx, uris);
      await this.refresh();
      // 区分新增 / 已存在 / 失败三种情况，给出精确提示
      if (result.imported.length === 0 && result.duplicates.length === 0) {
        promptAction.showToast({ message: '导入失败' });
      } else if (result.imported.length === 0) {
        // 全部已存在
        promptAction.showToast({
          message: result.duplicates.length === 1
            ? '书库中已有此书'
            : `书库中已有这 ${result.duplicates.length} 本书`
        });
      } else if (result.duplicates.length === 0) {
        // 全部新导入
        promptAction.showToast({ message: `成功导入 ${result.imported.length} 本书` });
      } else {
        // 部分新 + 部分已存在
        promptAction.showToast({
          message: `新增 ${result.imported.length} 本，${result.duplicates.length} 本已存在`
        });
      }
    } catch (e) {
      Logger.error('LibraryPage', 'import failed: %{public}s', JSON.stringify(e));
      promptAction.showToast({ message: '导入失败' });
    } finally {
      this.isLoading = false;
    }
  }

  private onBookClick(book: BookInfo) {
    if (this.isMultiSelectMode) {
      this.toggleSelect(book.id);
    } else {
      router.pushUrl({
        url: 'pages/ReaderPage',
        params: { bookId: book.id }
      });
    }
  }

  private onBookLongPress(book: BookInfo) {
    if (this.isMultiSelectMode) {
      // 已在多选模式，切换选中
      this.toggleSelect(book.id);
    } else {
      // 长按直接进入多选模式
      this.isMultiSelectMode = true;
      this.selectedIds = new Set([book.id]);
      this.selectedCount = 1;
    }
  }

  // ========== 多选模式 ==========

  private toggleSelect(id: string) {
    const newSet = new Set(this.selectedIds);
    if (newSet.has(id)) {
      newSet.delete(id);
    } else {
      newSet.add(id);
    }
    this.selectedIds = newSet;
    this.selectedCount = newSet.size;
    if (newSet.size === 0) {
      this.exitMultiSelect();
    }
  }

  private selectAll() {
    const newSet = new Set<string>();
    for (const b of this.filteredBooks) {
      newSet.add(b.id);
    }
    this.selectedIds = newSet;
    this.selectedCount = newSet.size;
  }

  private exitMultiSelect() {
    this.isMultiSelectMode = false;
    this.selectedIds = new Set();
    this.selectedCount = 0;
  }

  private async batchAddToShelf() {
    const ids = Array.from(this.selectedIds);
    if (ids.length === 0) {
      promptAction.showToast({ message: '请先选择书本' });
      return;
    }
    await BookLibraryService.addToShelfBatch(ids);
    promptAction.showToast({ message: `已加入书架 ${ids.length} 本` });
    this.exitMultiSelect();
    await this.refresh();
  }

  // Bug2修复：永久删除选中的书本
  private async batchDelete() {
    const ids = Array.from(this.selectedIds);
    if (ids.length === 0) {
      promptAction.showToast({ message: '请先选择书本' });
      return;
    }
    await BookLibraryService.removeBatch(this.ctx, ids);
    promptAction.showToast({ message: `已删除 ${ids.length} 本书` });
    this.exitMultiSelect();
    await this.refresh();
  }

  // 分享选中的书本到其他应用/设备
  private async batchShare() {
    const ids = Array.from(this.selectedIds);
    if (ids.length === 0) {
      promptAction.showToast({ message: '请先选择书本' });
      return;
    }
    const selected = this.books.filter((b: BookInfo): boolean => ids.includes(b.id));
    if (selected.length === 0) {
      promptAction.showToast({ message: '未找到选中书本' });
      return;
    }
    promptAction.showToast({ message: `正在准备分享 ${selected.length} 本书...` });
    await ShareService.shareBooks(this.ctx, selected);
    // 分享不退出多选模式，用户可继续操作
  }
}
