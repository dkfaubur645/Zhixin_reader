/**
 * 书架分组实体
 */
export interface BookGroup {
  /** UUID */
  id: string;
  /** 分组名称 */
  name: string;
  /** 排序序号 */
  sortIndex: number;
  /** 创建时间戳 */
  createdAt: number;
}

export function createGroup(name: string, sortIndex: number): BookGroup {
  return {
    id: generateGroupId(),
    name,
    sortIndex,
    createdAt: Date.now()
  };
}

export function generateGroupId(): string {
  return `g_${Date.now()}_${Math.floor(Math.random() * 1000000)}`;
}
