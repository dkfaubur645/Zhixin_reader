import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { ShareReceiveService } from '../service/ShareReceiveService';
import { PreferencesService } from '../service/PreferencesService';
import { ContinueService } from '../service/ContinueService';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  // 保存 want 供 onWindowStageCreate 判断是否为接续启动
  private want: Want | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.want = want;
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, 'ZhiXin', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, 'ZhiXin', '%{public}s', 'Ability onCreate');
    // 打印完整 want 便于调试（接续/分享/文件管理器打开 want 结构各不同）
    hilog.info(DOMAIN, 'ZhiXin', 'onCreate want: action=%{public}s, uri=%{public}s, params=%{public}s',
      want.action ?? 'null', want.uri ?? 'null', JSON.stringify(want.parameters ?? {}));
    // 初始化持久化服务
    try {
      PreferencesService.getInstance().init(this.context);
    } catch (err) {
      hilog.warn(DOMAIN, 'ZhiXin', 'PreferencesService init failed: %{public}s', JSON.stringify(err));
    }
    // 区分接续恢复 vs 分享接收
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION) {
      hilog.info(DOMAIN, 'ZhiXin', 'Launched by continuation');
      try {
        this.context.setMissionContinueState(AbilityConstant.ContinueState.ACTIVE);
      } catch (err) {
        hilog.warn(DOMAIN, 'ZhiXin', 'setMissionContinueState failed: %{public}s', JSON.stringify(err));
      }
      ContinueService.restoreFromWant(this.context, want);
    } else {
      try {
        ShareReceiveService.handleWant(this.context, want);
      } catch (err) {
        hilog.warn(DOMAIN, 'ZhiXin', 'handleWant on create failed: %{public}s', JSON.stringify(err));
      }
    }
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'ZhiXin', '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'ZhiXin', '%{public}s', 'Ability onWindowStageCreate');
    this.initWindowAndLoadContent(windowStage, false);
  }

  /**
   * 接续场景回调（冷启动）：注意接续时系统不会调用 onWindowStageCreate，必须实现此方法
   * 否则目的端窗口不会加载任何页面 → 用户看到 splash 图标放大后进不去主页/阅读器
   */
  onWindowStageRestore(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'ZhiXin', '%{public}s', 'Ability onWindowStageRestore (continuation)');
    this.initWindowAndLoadContent(windowStage, true);
  }

  /**
   * 窗口初始化 + 加载目标页面的公共方法
   * 接续启动（isContinue=true）时：直接加载 ReaderPage（ContinueService 已在 onCreate/onNewWant 写好 pending 上下文）
   * 正常启动（isContinue=false）时：有 pending 上下文也加载 ReaderPage，否则加载 Index
   */
  private initWindowAndLoadContent(windowStage: window.WindowStage, fromContinue: boolean): void {
    try {
      const mainWin = windowStage.getMainWindowSync();
      mainWin.setWindowLayoutFullScreen(true);
      // 状态栏/导航条背景色始终设为透明，由各页面的 expandSafeArea 背景色覆盖
      // 这样页面转场时，状态栏区域随 opacity 动画同步过渡，避免顶部色差/闪烁
      const isDark = this.context.config?.colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
      const barContent = isDark ? '#FFFFFF' : '#000000';
      mainWin.setWindowSystemBarProperties({
        statusBarColor: '#00000000',
        statusBarContentColor: barContent,
        navigationBarColor: '#00000000',
        navigationBarContentColor: barContent
      });
      // 获取系统避让区域（状态栏 + 底部导航条），存入 AppStorage 供全应用避让使用
      // 上架审核要求：底部控件避让手势导航条 ≥ 28vp，必须用真实值不能硬编码
      const uiCtx = mainWin.getUIContext();
      try {
        const sysArea = mainWin.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
        const statusBarHeight = uiCtx.px2vp(sysArea.topRect.height);
        const navBarHeight = uiCtx.px2vp(sysArea.bottomRect.height);
        AppStorage.setOrCreate('statusBarHeight', statusBarHeight);
        AppStorage.setOrCreate('navigationBarHeight', navBarHeight);
        hilog.info(DOMAIN, 'ZhiXin', 'statusBar=%{public}f vp, navBar=%{public}f vp', statusBarHeight, navBarHeight);
      } catch (e2) {
        // 兜底：getWindowAvoidArea 失败时给一个安全默认值
        AppStorage.setOrCreate('statusBarHeight', 36);
        AppStorage.setOrCreate('navigationBarHeight', 32);
        hilog.warn(DOMAIN, 'ZhiXin', 'getWindowAvoidArea failed, use default. %{public}s', JSON.stringify(e2));
      }
    } catch (err) {
      hilog.warn(DOMAIN, 'ZhiXin', 'setWindowLayoutFullScreen failed: %{public}s', JSON.stringify(err));
    }
    // 接续/兜底：ContinueService.restoreFromWant 已在 onCreate/onNewWant 中把 pending 置为 true
    // 直接加载 ReaderPage，避免先加载 Index 再 router.pushUrl 跳转导致 splash 长时间停留
    let continueCtx = ContinueService.peekContext();
    if (!continueCtx && this.want) {
      const wantParams = (this.want.parameters ?? {}) as Record<string, Object>;
      const wantBookId = wantParams['bookId'];
      if (wantBookId !== undefined && wantBookId !== null && String(wantBookId).length > 0) {
        hilog.info(DOMAIN, 'ZhiXin', 'fallback restoreFromWant: bookId=%{public}s', String(wantBookId));
        ContinueService.restoreFromWant(this.context, this.want);
        continueCtx = ContinueService.peekContext();
      }
    }
    const targetUrl = continueCtx ? 'pages/ReaderPage' : 'pages/Index';
    hilog.info(DOMAIN, 'ZhiXin', 'loadContent target=%{public}s, fromContinue=%{public}s, bookId=%{public}s',
      targetUrl, fromContinue ? 'true' : 'false',
      continueCtx ? continueCtx.bookId : 'null');
    windowStage.loadContent(targetUrl, (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'ZhiXin', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'ZhiXin', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'ZhiXin', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'ZhiXin', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'ZhiXin', '%{public}s', 'Ability onBackground');
  }

  /**
   * 跨设备流转：源端发起时回调，填充阅读上下文到 wantParam
   */
  onContinue(wantParam: Record<string, Object>): AbilityConstant.OnContinueResult {
    hilog.info(DOMAIN, 'ZhiXin', 'onContinue called');
    ContinueService.fillWantParam(this.context, wantParam);
    return AbilityConstant.OnContinueResult.AGREE;
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'ZhiXin', 'onNewWant: %{public}s', JSON.stringify(want?.parameters ?? {}));
    if (launchParam.launchReason === AbilityConstant.LaunchReason.CONTINUATION) {
      ContinueService.restoreFromWant(this.context, want);
    } else {
      try {
        ShareReceiveService.handleWant(this.context, want);
      } catch (err) {
        hilog.warn(DOMAIN, 'ZhiXin', 'handleWant on new want failed: %{public}s', JSON.stringify(err));
      }
    }
    try {
      this.context.eventHub.emit('onNewWant', want);
    } catch (err) {
      hilog.warn(DOMAIN, 'ZhiXin', 'eventHub emit failed: %{public}s', JSON.stringify(err));
    }
  }
}
