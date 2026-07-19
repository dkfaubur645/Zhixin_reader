import { common } from '@kit.AbilityKit';
import { router, promptAction } from '@kit.ArkUI';
import { BookInfo } from '../model/BookInfo';
import { BookGroup } from '../model/BookGroup';
import { BookShelfService } from '../service/BookShelfService';
import { BookLibraryService } from '../service/BookLibraryService';
import { ShareService } from '../service/ShareService';
import { BookCard } from '../components/BookCard';
import { EmptyState } from '../components/EmptyState';
import { GridUtils } from '../utils/GridUtils';
import { display } from '@kit.ArkUI';

@Component
export struct BookShelfPage {
  @State groups: BookGroup[] = [];
  @State books: BookInfo[] = [];
  @State allShelfBooks: BookInfo[] = [];
  @State currentGroupId: string = 'all';
  @State selectedIds: Set<string> = new Set();
  @State showGroupSelect: boolean = false;
  @State showGroupAction: boolean = false;
  @State showCreateGroup: boolean = false;
  @State showRenameGroup: boolean = false;
  @State actionGroupId: string = '';
  @State actionGroupName: string = '';
  @State groupInputName: string = '';
  @State pendingMoveIds: string[] = [];
  // 底部导航条高度（来自 EntryAbility），用于底部 TabBar 避让
  @StorageProp('navigationBarHeight') navBarHeight: number = 0;
  // 书架网格列数（按屏宽自适应：手机 3 列，平板 5-6 列）
  @State shelfGridColumns: number = GridUtils.calcColumns(
    px2vp(display.getDefaultDisplaySync().width) - 32
  );
  // 分组视图弹窗内网格列数（弹窗宽度是屏幕 80%，列数相应减少）
  @State groupViewGridColumns: number = GridUtils.calcColumns(
    px2vp(display.getDefaultDisplaySync().width) * 0.8 - 40
  );
  @State viewingGroup: BookGroup | null = null;
  @State viewingGroupBooks: BookInfo[] = [];
  @State groupViewSelectedIds: Set<string> = new Set();

  @Consume('shelfMultiSelect') isMultiSelectMode: boolean;
  @Consume('shelfSelectedCount') selectedCount: number;
  @Consume('shelfAction') @Watch('onActionChange') shelfAction: number;
  @Consume('refreshTrigger') @Watch('onRefreshTrigger') refreshTrigger: number;
  @Consume('groupViewMultiSelect') isGroupViewMultiSelect: boolean;
  @Consume('groupViewSelectedCount') groupViewSelectedCount: number;
  @Consume('groupViewAction') @Watch('onGroupViewActionChange') groupViewAction: number;

  private ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;

  async aboutToAppear() {
    await this.refreshAll();
  }

  private onRefreshTrigger(): void {
    this.refreshAll();
  }

  onPageShow() {
    this.refreshAll();
  }

  private onActionChange(): void {
    if (this.shelfAction === 1) {
      this.selectAll();
    } else if (this.shelfAction === 2) {
      this.batchMoveToGroup();
    } else if (this.shelfAction === 3) {
      this.exitMultiSelect();
    } else if (this.shelfAction === 4) {
      this.batchRemoveFromShelf();
    } else if (this.shelfAction === 5) {
      this.batchShare();
    }
    this.shelfAction = 0;
  }

  private onGroupViewActionChange(): void {
    if (this.groupViewAction === 1) {
      this.groupViewSelectAll();
    } else if (this.groupViewAction === 2) {
      this.exitGroupViewMultiSelect();
    } else if (this.groupViewAction === 3) {
      this.batchRemoveFromGroup();
    } else if (this.groupViewAction === 4) {
      this.batchShareGroupView();
    }
    this.groupViewAction = 0;
  }

  async refreshAll() {
    this.groups = await BookShelfService.listGroups();
    this.allShelfBooks = await BookShelfService.listBooksInGroup('all');
    await this.refreshBooks();
    if (this.viewingGroup) {
      const updated = this.groups.find((g: BookGroup) => g.id === this.viewingGroup!.id);
      if (updated) {
        this.viewingGroup = updated;
      }
      this.viewingGroupBooks = await BookShelfService.listBooksInGroup(this.viewingGroup.id);
    }
  }

  async refreshBooks() {
    const allBooks = await BookShelfService.listBooksInGroup('all');
    if (this.currentGroupId === 'all') {
      this.books = allBooks.filter((b: BookInfo) => !b.groupId || b.groupId.length === 0);
    } else {
      this.books = await BookShelfService.listBooksInGroup(this.currentGroupId);
    }
    // 按 lastReadTime 降序排列
    this.books.sort((a: BookInfo, b: BookInfo) => b.lastReadTime - a.lastReadTime);
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Column() {
        Column().height(52)

        if (this.allShelfBooks.length === 0 && this.groups.length === 0) {
          EmptyState({
            title: '书架还没有书本',
            desc: '去书库长按书本，加入书架吧'
          })
        } else {
          this.shelfGridView()
        }
      }
      .width('100%')
      .height('100%')

      if (this.showGroupSelect) {
        this.groupSelectDialog()
      }

      if (this.showGroupAction) {
        this.groupActionDialog()
      }

      if (this.viewingGroup !== null) {
        this.groupViewDialog()
      }

      // 重命名/创建分组弹窗放在最后，确保层级在最顶层
      if (this.showCreateGroup) {
        this.createGroupDialog()
      }

      if (this.showRenameGroup) {
        this.renameGroupDialog()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  shelfGridView() {
    Grid() {
      if (this.currentGroupId === 'all') {
        ForEach(this.groups, (group: BookGroup) => {
          GridItem() {
            this.groupCard(group)
          }
        }, (group: BookGroup) => `${group.id}_${group.name}_${group.sortIndex}`)
      }

      ForEach(this.books, (book: BookInfo) => {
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
    .columnsTemplate(GridUtils.buildColumnsTemplate(this.shelfGridColumns))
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
        if (newCols !== this.shelfGridColumns) {
          this.shelfGridColumns = newCols;
        }
      }
    })
  }

  @Builder
  groupCard(group: BookGroup) {
    Column() {
      Stack() {
        this.renderGroupThumbnails(group.id)
      }
      .width('100%')
      .aspectRatio(0.71)
      .borderRadius(8)
      .border({ width: 1, color: $r('app.color.divider_color') })
      .clip(true)

      Text(group.name)
        .fontSize($r('app.float.small_font_size'))
        .fontColor($r('app.color.text_primary'))
        .margin({ top: 6 })
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Text(`${this.getGroupBookCount(group.id)} 本`)
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .onClick(() => {
      if (!this.isMultiSelectMode) {
        this.openGroupView(group);
      }
    })
    .gesture(
      LongPressGesture({ repeat: false, duration: 500 })
        .onAction(() => {
          if (this.isMultiSelectMode) return;
          this.actionGroupId = group.id;
          this.actionGroupName = group.name;
          this.showGroupAction = true;
        })
    )
  }

  @Builder
  renderGroupThumbnails(groupId: string) {
    Grid() {
      if (this.getGroupBookCount(groupId) === 0) {
        GridItem() {
          Column() {
            Text('暂无')
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .height('100%')
          .backgroundColor($r('app.color.group_bg_normal'))
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
        }
      } else {
        ForEach(this.getGroupBooks(groupId).slice(0, 4), (book: BookInfo, idx: number) => {
          GridItem() {
            Column() {
              Text(book.title.length > 4 ? book.title.substring(0, 4) : book.title)
                .fontSize(10)
                .fontColor(Color.White)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .width('100%')
            .height('100%')
            .backgroundColor(book.coverColor)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
          }
        }, (book: BookInfo, idx: number) => `${groupId}_${idx}_${book.id}`)
      }
    }
    .columnsTemplate('1fr 1fr')
    .rowsTemplate('1fr 1fr')
    .columnsGap(2)
    .rowsGap(2)
    .width('100%')
    .height('100%')
  }

  private getGroupBooks(groupId: string): BookInfo[] {
    return this.allShelfBooks.filter((b: BookInfo) => b.groupId === groupId);
  }

  @Builder
  groupViewDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .onClick(() => {
          if (this.isGroupViewMultiSelect) {
            this.exitGroupViewMultiSelect();
          } else {
            this.closeGroupView();
          }
        })

      Column() {
        // 标题栏（多选时显示已选数量，非多选时显示分组名+重命名+关闭）
        Row() {
          if (this.isGroupViewMultiSelect) {
            Text(`已选 ${this.groupViewSelectedIds.size} 本`)
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)
          } else {
            Text(this.viewingGroup ? this.viewingGroup.name : '')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor($r('app.color.text_primary'))
              .layoutWeight(1)
          }

          if (!this.isGroupViewMultiSelect) {
            Text('重命名')
              .fontSize(14)
              .fontColor($r('app.color.primary_color'))
              .padding({ left: 12 })
              .onClick(() => {
                this.groupInputName = this.viewingGroup ? this.viewingGroup.name : '';
                this.actionGroupId = this.viewingGroup ? this.viewingGroup.id : '';
                this.actionGroupName = this.viewingGroup ? this.viewingGroup.name : '';
                this.showRenameGroup = true;
              })
            Text('✕')
              .fontSize(18)
              .fontColor($r('app.color.text_tertiary'))
              .padding({ left: 12, right: 4 })
              .onClick(() => { this.closeGroupView(); })
          }
        }
        .width('100%')
        .padding({ left: 20, right: 20, top: 20, bottom: 12 })

        if (this.viewingGroupBooks.length === 0) {
          Column() {
            Text('该分组没有书本')
              .fontSize(14)
              .fontColor($r('app.color.text_tertiary'))
              .margin({ top: 40, bottom: 40 })
          }
          .width('100%')
          .layoutWeight(1)
        } else {
          Scroll() {
            Grid() {
              ForEach(this.viewingGroupBooks, (book: BookInfo) => {
                GridItem() {
                  BookCard({
                    book: book,
                    isMultiSelectMode: this.isGroupViewMultiSelect,
                    isSelected: this.groupViewSelectedIds.has(book.id),
                    onBookClick: (b: BookInfo): void => {
                      this.onGroupViewBookClick(b);
                    },
                    onBookLongPress: (b: BookInfo): void => {
                      this.onGroupViewBookLongPress(b);
                    }
                  })
                }
              }, (book: BookInfo) => book.id)
            }
            .columnsTemplate(GridUtils.buildColumnsTemplate(this.groupViewGridColumns))
            .columnsGap('16vp')
            .rowsGap('20vp')
            .padding({ left: 20, right: 20, top: 4, bottom: 20 })
            .width('100%')
            .onAreaChange((_old: Area, area: Area) => {
              // 弹窗宽度变化时重新计算列数
              const w = area.width as number;
              if (w > 0) {
                const newCols = GridUtils.calcColumns(w - 40);
                if (newCols !== this.groupViewGridColumns) {
                  this.groupViewGridColumns = newCols;
                }
              }
            })
          }
          .scrollBar(BarState.Off)
          .layoutWeight(1)
          .width('100%')
        }
      }
      .width('80%')
      .height('50%')
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius(16)
      .onClick(() => {})
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  groupSelectDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask_bg'))
        .onClick(() => { this.showGroupSelect = false; })

      Column() {
        Text('移动到分组')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ top: 20, bottom: 12 })

        Text('+ 新建分组')
          .fontSize(15)
          .fontColor($r('app.color.primary_color'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ left: 24, right: 24, top: 14, bottom: 14 })
          .border({ width: { bottom: 0.5 }, color: $r('app.color.divider_color') })
          .onClick(() => {
            this.showGroupSelect = false;
            this.groupInputName = '';
            this.showCreateGroup = true;
          })

        if (this.groups.length === 0) {
          Text('暂无分组，请新建')
            .fontSize(14)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 20, bottom: 20 })
        } else {
          Scroll() {
            Column() {
              ForEach(this.groups, (g: BookGroup) => {
                Text(g.name)
                  .fontSize(15)
                  .fontColor($r('app.color.text_primary'))
                  .width('100%')
                  .padding({ left: 24, right: 24, top: 14, bottom: 14 })
                  .border({ width: { bottom: 0.5 }, color: $r('app.color.divider_color') })
                  .onClick(() => this.doMoveToGroup(g.id))
              }, (g: BookGroup) => g.id)
            }
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .constraintSize({ maxHeight: 300 })
        }

        Text('取消')
          .fontSize(15)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 14, bottom: 14 })
          .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
          .onClick(() => { this.showGroupSelect = false; })
      }
      .width('80%')
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius(16)
      .onClick(() => {})
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  groupActionDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask_bg'))
        .onClick(() => { this.showGroupAction = false; })

      Column() {
        Text(this.actionGroupName)
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ top: 20, bottom: 8 })

        Text('重命名')
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 14, bottom: 14 })
          .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
          .onClick(() => {
            this.showGroupAction = false;
            this.groupInputName = this.actionGroupName;
            this.showRenameGroup = true;
          })

        Text('删除分组')
          .fontSize(15)
          .fontColor('#E55A2B')
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 14, bottom: 14 })
          .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
          .onClick(() => this.doDeleteGroup())

        Text('取消')
          .fontSize(15)
          .fontColor($r('app.color.text_secondary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 14, bottom: 14 })
          .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
          .onClick(() => { this.showGroupAction = false; })
      }
      .width('80%')
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius(16)
      .onClick(() => {})
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  createGroupDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask_bg'))
        .onClick(() => {
          this.showCreateGroup = false;
          this.groupInputName = '';
        })

      Column() {
        Text('新建分组')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ top: 20, bottom: 16 })

        TextInput({ placeholder: '请输入分组名称', text: this.groupInputName })
          .width('85%')
          .height(44)
          .fontSize(15)
          .onChange((val: string) => { this.groupInputName = val; })

        Row() {
          Text('取消')
            .fontSize(15)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .padding({ top: 14, bottom: 14 })
            .onClick(() => {
              this.showCreateGroup = false;
              this.groupInputName = '';
            })

          Text('确定')
            .fontSize(15)
            .fontColor($r('app.color.primary_color'))
            .fontWeight(FontWeight.Bold)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .padding({ top: 14, bottom: 14 })
            .border({ width: { left: 0.5 }, color: $r('app.color.divider_color') })
            .onClick(() => this.doCreateGroup())
        }
        .width('100%')
        .margin({ top: 16 })
        .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
      }
      .width('85%')
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius(16)
      .onClick(() => {})
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  renameGroupDialog() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.mask_bg'))
        .onClick(() => {
          this.showRenameGroup = false;
          this.groupInputName = '';
        })

      Column() {
        Text('重命名分组')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .margin({ top: 20, bottom: 16 })

        TextInput({ placeholder: '请输入新名称', text: this.groupInputName })
          .width('85%')
          .height(44)
          .fontSize(15)
          .onChange((val: string) => { this.groupInputName = val; })

        Row() {
          Text('取消')
            .fontSize(15)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .padding({ top: 14, bottom: 14 })
            .onClick(() => {
              this.showRenameGroup = false;
              this.groupInputName = '';
            })

          Text('确定')
            .fontSize(15)
            .fontColor($r('app.color.primary_color'))
            .fontWeight(FontWeight.Bold)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .padding({ top: 14, bottom: 14 })
            .border({ width: { left: 0.5 }, color: $r('app.color.divider_color') })
            .onClick(() => this.doRenameGroup())
        }
        .width('100%')
        .margin({ top: 16 })
        .border({ width: { top: 0.5 }, color: $r('app.color.divider_color') })
      }
      .width('85%')
      .backgroundColor($r('app.color.card_bg'))
      .borderRadius(16)
      .onClick(() => {})
    }
    .width('100%')
    .height('100%')
  }

  private getGroupBookCount(groupId: string): number {
    return this.allShelfBooks.filter((b: BookInfo) => b.groupId === groupId).length;
  }

  private async openGroupView(group: BookGroup) {
    this.viewingGroup = group;
    this.viewingGroupBooks = await BookShelfService.listBooksInGroup(group.id);
    this.isGroupViewMultiSelect = false;
    this.groupViewSelectedCount = 0;
    this.groupViewSelectedIds = new Set();
  }

  private closeGroupView() {
    this.viewingGroup = null;
    this.isGroupViewMultiSelect = false;
    this.groupViewSelectedCount = 0;
    this.groupViewSelectedIds = new Set();
  }

  private async doCreateGroup() {
    const name = this.groupInputName.trim();
    if (name.length === 0) {
      promptAction.showToast({ message: '分组名称不能为空' });
      return;
    }
    this.showCreateGroup = false;
    const wasFromMove = this.pendingMoveIds.length > 0;
    const group = await BookShelfService.createGroup(name);
    this.groupInputName = '';
    promptAction.showToast({ message: '分组已创建' });
    await this.refreshAll();
    if (wasFromMove) {
      await this.doMoveToGroup(group.id);
    }
  }

  private async doRenameGroup() {
    const name = this.groupInputName.trim();
    if (name.length === 0) {
      promptAction.showToast({ message: '分组名称不能为空' });
      return;
    }
    this.showRenameGroup = false;
    this.groupInputName = '';
    await BookShelfService.renameGroup(this.actionGroupId, name);
    promptAction.showToast({ message: '已重命名' });
    // 等待 Preferences 异步存储落盘完成，避免 refreshAll 读到旧数据
    await new Promise<void>((resolve: Function) => setTimeout(resolve, 100));
    await this.refreshAll();
    if (this.viewingGroup) {
      const updated = this.groups.find((g: BookGroup) => g.id === this.viewingGroup!.id);
      if (updated) {
        this.viewingGroup = updated;
      }
    }
  }

  private async doDeleteGroup() {
    this.showGroupAction = false;
    await BookShelfService.deleteGroup(this.actionGroupId);
    promptAction.showToast({ message: '分组已删除' });
    if (this.viewingGroup && this.viewingGroup.id === this.actionGroupId) {
      this.closeGroupView();
    }
    await this.refreshAll();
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
      this.toggleSelect(book.id);
    } else {
      this.isMultiSelectMode = true;
      this.selectedIds = new Set([book.id]);
      this.selectedCount = 1;
    }
  }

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
    for (const b of this.books) {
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

  private batchMoveToGroup() {
    const ids = Array.from(this.selectedIds);
    if (ids.length === 0) {
      promptAction.showToast({ message: '请先选择书本' });
      return;
    }
    this.pendingMoveIds = ids;
    this.showGroupSelect = true;
  }

  private async doMoveToGroup(groupId: string) {
    this.showGroupSelect = false;
    const count = this.pendingMoveIds.length;
    await BookLibraryService.moveToGroup(this.pendingMoveIds, groupId);
    this.pendingMoveIds = [];
    promptAction.showToast({ message: `已移动 ${count} 本书` });
    this.exitMultiSelect();
    await this.refreshAll();
  }

  private async batchRemoveFromShelf() {
    const ids = Array.from(this.selectedIds);
    if (ids.length === 0) {
      promptAction.showToast({ message: '请先选择书本' });
      return;
    }
    for (const id of ids) {
      await BookLibraryService.toggleShelf(id);
    }
    promptAction.showToast({ message: `已移出书架 ${ids.length} 本` });
    this.exitMultiSelect();
    await this.refreshAll();
  }

  // 分享书架选中的书本到其他应用/设备
  private async batchShare() {
    const ids = Array.from(this.selectedIds);
    if (ids.length === 0) {
      promptAction.showToast({ message: '请先选择书本' });
      return;
    }
    const selected = this.allShelfBooks.filter((b: BookInfo): boolean => ids.includes(b.id));
    if (selected.length === 0) {
      promptAction.showToast({ message: '未找到选中书本' });
      return;
    }
    promptAction.showToast({ message: `正在准备分享 ${selected.length} 本书...` });
    await ShareService.shareBooks(this.ctx, selected);
  }

  // ========== 分组内多选 ==========

  private onGroupViewBookClick(book: BookInfo) {
    if (this.isGroupViewMultiSelect) {
      this.toggleGroupViewSelect(book.id);
    } else {
      this.viewingGroup = null;
      router.pushUrl({
        url: 'pages/ReaderPage',
        params: { bookId: book.id }
      });
    }
  }

  private onGroupViewBookLongPress(book: BookInfo) {
    if (!this.isGroupViewMultiSelect) {
      this.isGroupViewMultiSelect = true;
      this.groupViewSelectedIds = new Set([book.id]);
      this.groupViewSelectedCount = 1;
    } else {
      this.toggleGroupViewSelect(book.id);
    }
  }

  private toggleGroupViewSelect(id: string) {
    const newSet = new Set(this.groupViewSelectedIds);
    if (newSet.has(id)) {
      newSet.delete(id);
    } else {
      newSet.add(id);
    }
    this.groupViewSelectedIds = newSet;
    this.groupViewSelectedCount = newSet.size;
    if (newSet.size === 0) {
      this.exitGroupViewMultiSelect();
    }
  }

  private groupViewSelectAll() {
    const newSet = new Set<string>();
    for (const b of this.viewingGroupBooks) {
      newSet.add(b.id);
    }
    this.groupViewSelectedIds = newSet;
    this.groupViewSelectedCount = newSet.size;
  }

  private exitGroupViewMultiSelect() {
    this.isGroupViewMultiSelect = false;
    this.groupViewSelectedIds = new Set();
    this.groupViewSelectedCount = 0;
  }

  private async batchRemoveFromGroup() {
    const ids = Array.from(this.groupViewSelectedIds);
    if (ids.length === 0) {
      promptAction.showToast({ message: '请先选择书本' });
      return;
    }
    await BookLibraryService.moveToGroup(ids, undefined);
    promptAction.showToast({ message: `已移出分组 ${ids.length} 本` });
    this.exitGroupViewMultiSelect();
    await this.refreshAll();
  }

  // 分享分组视图选中的书本
  private async batchShareGroupView() {
    const ids = Array.from(this.groupViewSelectedIds);
    if (ids.length === 0) {
      promptAction.showToast({ message: '请先选择书本' });
      return;
    }
    const selected = this.viewingGroupBooks.filter((b: BookInfo): boolean => ids.includes(b.id));
    if (selected.length === 0) {
      promptAction.showToast({ message: '未找到选中书本' });
      return;
    }
    promptAction.showToast({ message: `正在准备分享 ${selected.length} 本书...` });
    await ShareService.shareBooks(this.ctx, selected);
  }
}
