# 执心阅读器 (ZhiXin Reader)

基于 HarmonyOS 的纯本地 TXT 电子书阅读器，零网络依赖，支持书架管理、全功能阅读、TTS 朗读、跨设备流转和多端分享。

## 功能特性

### 书库管理
- TXT 文件导入（单本/批量，最多 20 本）
- 智能去重（基于书名+字数的 FNV-1a 指纹算法）
- 编码自动检测（UTF-8 / UTF-16 / GBK）
- 书名自动清洗（去除完本、精校版等后缀）
- 搜索、分组、批量操作

### 阅读器
- **上下滚动（瀑布流）**：连续无限滚动，沉浸式阅读
- **左右翻页（仿真）**：基于屏幕高度自动分页，Swiper 翻页
- 字号、行距、字体、背景主题、亮度的全方位自定义
- 6 种章节标题正则匹配，自动生成章节目录
- 精确的阅读进度保存与恢复

### TTS 语音朗读
- 离线优先（华为 Core Speech Kit），在线回退
- 段落级朗读，长段落自动切分子段
- 播放/暂停/上一段/下一段控制
- 朗读段落实时高亮

### 分享与流转
- 系统分享出站（真实 TXT 文件分享）
- 双通道分享入站接收
- 碰一碰分享（harmonyShare）
- 跨设备接续（基于指纹匹配，不传输文件内容）

### 阅读统计
- 阅读时长累计
- 最近阅读排序
- 深色模式 / 夜间模式适配

## 技术栈

| 层面 | 技术 |
|------|------|
| 语言 | ArkTS (TypeScript) |
| 应用模式 | Stage 模式 (HarmonyOS API 6.1.1) |
| UI 框架 | ArkUI 声明式 |
| 持久化 | @ohos.data.preferences |
| 文件操作 | @ohos.file.fs |
| TTS | @kit.CoreSpeechKit |
| 分享 | @kit.ShareKit |
| 备份 | EntryBackupAbility |
| 外部依赖 | **零** npm 三方库，纯 HarmonyOS SDK |

## 目录结构

```
├── entry/src/main/ets/
│   ├── entryability/         # 主入口、接续、分享接收
│   ├── model/                # 数据模型 (BookInfo, Chapter, Settings 等)
│   ├── service/              # 业务服务层
│   │   ├── PreferencesService    # 持久化服务
│   │   ├── BookLibraryService    # 书库 CRUD
│   │   ├── BookShelfService      # 书架分组
│   │   ├── FileImportService     # 文件导入 + 指纹去重
│   │   ├── ChapterParserService  # 章节解析
│   │   ├── ShareService          # 分享出站
│   │   ├── ShareReceiveService   # 分享入站
│   │   ├── KnockShareService     # 碰一碰分享
│   │   ├── ContinueService       # 跨设备流转
│   │   └── TtsService            # TTS 朗读
│   ├── pages/                # 页面
│   │   ├── Index                 # 主框架 (书架/书库/我的)
│   │   ├── BookShelfPage         # 书架页
│   │   ├── LibraryPage           # 书库页
│   │   ├── ReaderPage            # 阅读器
│   │   ├── ProfilePage           # 我的 (统计)
│   │   └── SettingsPage          # 阅读设置
│   ├── components/           # 可复用组件
│   └── utils/                # 工具类 (编码检测、日志、正则等)
└── AppScope/                 # 应用级配置
```

## 构建运行

1. 安装 [DevEco Studio](https://developer.huawei.com/consumer/cn/deveco-studio/)
2. 克隆本项目
3. 用 DevEco Studio 打开，同步工程
4. 连接 HarmonyOS 设备或启动模拟器
5. 点击 Run 运行

> 需要配置 HarmonyOS 应用签名证书（signing/ 目录），已通过 .gitignore 排除。

## 设备支持

- HarmonyOS 手机
- HarmonyOS 平板

## License

暂未设置，目前为私有仓库。
