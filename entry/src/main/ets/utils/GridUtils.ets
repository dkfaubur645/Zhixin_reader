/**
 * 网格布局工具：根据屏幕宽度自适应计算列数
 *
 * 设计目标：
 * - 手机竖屏（~360vp）：3 列
 * - 手机横屏（~640-720vp）：4-5 列
 * - 平板竖屏（~800vp）：5 列
 * - 平板横屏（~1280vp+）：6 列
 *
 * 算法：每列最小 130vp，最大 6 列，最小 3 列
 */
export class GridUtils {
  // 每列最小宽度（vp），低于此值文字会挤压
  private static readonly MIN_COLUMN_WIDTH: number = 130;
  // 最大列数（避免大屏一行过多书导致卡片太小）
  private static readonly MAX_COLUMNS: number = 6;
  // 最小列数（避免小屏只显示 2 列浪费空间）
  private static readonly MIN_COLUMNS: number = 3;
  // 网格左右 padding 总和（vp），用于计算可用宽度
  private static readonly HORIZONTAL_PADDING: number = 32;
  // 列间距（vp）
  private static readonly COLUMN_GAP: number = 16;

  /**
   * 根据可用宽度计算合适的列数
   * @param availableWidth 可用宽度（vp），通常是 Grid 组件的实际宽度
   * @returns 列数（3-6 之间）
   */
  static calcColumns(availableWidth: number): number {
    if (!availableWidth || availableWidth <= 0) {
      return GridUtils.MIN_COLUMNS;
    }
    // 扣除列间距后的可用宽度
    // N 列有 N-1 个 gap，所以 effectiveWidth = availableWidth - (N-1) * gap
    // 但 N 是要求的结果，先粗略估算：用 (availableWidth + gap) / (minWidth + gap)
    const approx = Math.floor(
      (availableWidth + GridUtils.COLUMN_GAP) /
      (GridUtils.MIN_COLUMN_WIDTH + GridUtils.COLUMN_GAP)
    );
    return Math.max(
      GridUtils.MIN_COLUMNS,
      Math.min(GridUtils.MAX_COLUMNS, approx)
    );
  }

  /**
   * 生成 columnsTemplate 字符串，例如 3 列 → '1fr 1fr 1fr'
   */
  static buildColumnsTemplate(columns: number): string {
    const n = Math.max(1, columns);
    const parts: string[] = [];
    for (let i = 0; i < n; i++) {
      parts.push('1fr');
    }
    return parts.join(' ');
  }
}
