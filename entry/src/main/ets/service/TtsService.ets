import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../utils/Logger';

/**
 * TTS 朗读状态
 */
export enum TtsState {
  IDLE = 0,
  INITIALIZING = 1,
  READY = 2,
  PLAYING = 3,
  PAUSED = 4,
  ERROR = 5
}

/**
 * TTS 内部子段（长段落切分用，不对外暴露）
 */
interface TtsSubSegment {
  text: string;
  index: number;
}

/**
 * 朗读进度回调
 * - onParagraphChange: 段落级回调，朗读到新段落时触发
 * - onSubSegmentChange: 子段级回调，朗读到新子段时触发（携带段落索引，用于正文高亮和翻页跟随）
 */
export interface TtsCallback {
  onStateChange?: (state: TtsState) => void;
  onParagraphChange?: (paragraphIdx: number, totalParagraphs: number, text: string) => void;
  onSubSegmentChange?: (paragraphIdx: number, currentSubIdx: number, totalSubInParagraph: number, text: string) => void;
  onChapterComplete?: () => void;
  onError?: (message: string) => void;
}

/**
 * 离线语音合成服务（基于华为 Core Speech Kit）
 *
 * 特性：
 * - 默认离线模式（online: 0），离线不可用时回退在线
 * - 聆小珊女声（person: 0）/ 凌飞哲男声（person: 1）
 * - 段落级朗读：以原文段落为单位，长段落内部自动切分子段（≤500字）
 * - 播放/暂停/停止/上一段/下一段（段落级）
 * - 语速可调（0.5-2.0）
 *
 * 限制：TTS 单次合成建议 ≤ 500 字符
 */
export class TtsService {
  private static readonly TAG = 'TtsService';
  private static readonly MAX_SUB_LEN = 500;
  private static instance: TtsService | null = null;

  private engine: textToSpeech.TextToSpeechEngine | null = null;
  private state: TtsState = TtsState.IDLE;
  private callback: TtsCallback | null = null;

  // 段落队列（原文段落）
  private paragraphs: string[] = [];
  private currentParagraphIdx: number = 0;
  // 当前段落内部的子段队列（长段落切分）
  private currentSubSegments: TtsSubSegment[] = [];
  private currentSubIdx: number = 0;
  // 当前请求 ID
  private requestId: string = '';
  // 用户主动停止标记
  private userStopped: boolean = false;
  // 引擎是否就绪
  private ready: boolean = false;
  // 初始化是否已执行
  private initStarted: boolean = false;
  // 是否需要在 onStart 时回调段落变化（确保高亮和音频同步）
  private needParagraphCallback: boolean = false;

  // 朗读参数
  private person: number = 0; // 0=聆小珊女声 1=凌飞哲男声

  private constructor() {}

  static getInstance(): TtsService {
    if (TtsService.instance === null) {
      TtsService.instance = new TtsService();
    }
    return TtsService.instance;
  }

  isReady(): boolean { return this.ready; }

  setCallback(cb: TtsCallback): void {
    this.callback = cb;
  }

  /**
   * 初始化引擎（离线优先，失败回退在线）
   * 幂等：重复调用不会重复初始化
   */
  init(): Promise<void> {
    if (this.initStarted) {
      return Promise.resolve();
    }
    this.initStarted = true;
    this.setState(TtsState.INITIALIZING);
    return this.createEngine(0).catch(() => {
      Logger.warn(TtsService.TAG, 'offline engine failed, fallback to online');
      this.initStarted = false;
      return this.createEngine(1).then(() => {
        this.initStarted = true;
      });
    });
  }

  /**
   * 创建引擎，online: 0=离线 1=在线
   */
  private createEngine(online: number): Promise<void> {
    return new Promise<void>((resolve, reject) => {
      const extraParam: Record<string, Object> = {
        'style': 'interaction-broadcast',
        'locate': 'CN',
        'name': 'ZhiXinTts'
      };
      const params: textToSpeech.CreateEngineParams = {
        language: 'zh-CN',
        person: this.person,
        online: online,
        extraParams: extraParam
      };
      textToSpeech.createEngine(params, (err: BusinessError, engine: textToSpeech.TextToSpeechEngine) => {
        if (err || !engine) {
          Logger.error(TtsService.TAG, `createEngine failed: ${err ? JSON.stringify(err) : 'null'}`);
          reject(err);
          return;
        }
        this.engine = engine;
        this.ready = true;
        this.setupListener();
        this.setState(TtsState.READY);
        Logger.info(TtsService.TAG, `engine ready, online=${online}, person=${this.person}`);
        resolve();
      });
    });
  }

  /**
   * 设置合成播报回调
   */
  private setupListener(): void {
    if (!this.engine) return;
    const listener: textToSpeech.SpeakListener = {
      onStart: (id: string, response: textToSpeech.StartResponse) => {
        Logger.info(TtsService.TAG, `onStart id=${id}`);
        // 在音频实际开始播放时才回调段落变化，确保高亮和音频同步
        if (this.needParagraphCallback) {
          this.needParagraphCallback = false;
          if (this.callback && this.callback.onParagraphChange) {
            const para = this.paragraphs[this.currentParagraphIdx] || '';
            this.callback.onParagraphChange(this.currentParagraphIdx, this.paragraphs.length, para);
          }
        }
      },
      onComplete: (id: string, response: textToSpeech.CompleteResponse) => {
        Logger.info(TtsService.TAG, `onComplete id=${id} type=${response?.type}`);
        // type=1 表示播报完成
        if (response && response.type === 1) {
          this.onSubSegmentComplete();
        }
      },
      onStop: (id: string, response: textToSpeech.StopResponse) => {
        Logger.info(TtsService.TAG, `onStop id=${id}`);
      },
      onData: (id: string, audio: ArrayBuffer, response: textToSpeech.SynthesisResponse) => {
        // 音频流由系统自动播放
      },
      onError: (id: string, errorCode: number, errorMessage: string) => {
        Logger.error(TtsService.TAG, `onError id=${id} code=${errorCode} msg=${errorMessage}`);
        if (this.callback && this.callback.onError) {
          this.callback.onError(`语音错误 ${errorCode}: ${errorMessage}`);
        }
        // 出错继续下一段，避免卡住
        this.onSubSegmentComplete();
      }
    };
    this.engine.setListener(listener);
  }

  /**
   * 开始朗读段落数组
   * @param paragraphs 段落文本数组（已去除段首缩进）
   * @param startIdx 开始朗读的段落索引（基于原数组，不过滤空段落，保持索引与 ReaderPage 一致）
   */
  speak(paragraphs: string[], startIdx: number = 0): void {
    if (!this.ready || !this.engine) {
      Logger.warn(TtsService.TAG, 'engine not ready');
      if (this.callback && this.callback.onError) {
        this.callback.onError('语音引擎未就绪');
      }
      return;
    }
    if (paragraphs.length === 0) return;

    this.stopInternal();
    this.userStopped = false;
    // 注意：不再过滤空段落，保持索引与 ReaderPage 的 paragraphIdx 严格一致
    // 空段落在 playParagraph 中自动跳过
    this.paragraphs = paragraphs;
    this.currentParagraphIdx = Math.max(0, Math.min(startIdx, paragraphs.length - 1));
    this.currentSubSegments = [];
    this.currentSubIdx = 0;
    this.playParagraph(this.currentParagraphIdx);
  }

  /**
   * 播放指定段落：先切分子段，再依次播报
   * 注意：段落变化回调延迟到 onStart 中触发，确保高亮和音频同步
   * 空段落自动跳过，保持索引不变
   */
  private playParagraph(idx: number): void {
    if (idx >= this.paragraphs.length) {
      // 当前章节全部段落朗读完成：通知 ReaderPage 跨章，不直接改状态
      // 清空段落防止重复触发
      this.paragraphs = [];
      this.currentParagraphIdx = 0;
      this.currentSubSegments = [];
      this.currentSubIdx = 0;
      this.needParagraphCallback = false;
      if (this.callback && this.callback.onChapterComplete) {
        this.callback.onChapterComplete();
      } else {
        // 无跨章回调，直接就绪
        this.setState(TtsState.READY);
      }
      return;
    }
    if (!this.engine) return;

    this.currentParagraphIdx = idx;
    const para = this.paragraphs[idx];
    // 空段落直接跳到下一段（递归，保持索引连续）
    if (para.trim().length === 0) {
      this.playParagraph(idx + 1);
      return;
    }
    // 设置标志，等 onStart 触发时再回调段落变化（确保音频已开始播放）
    this.needParagraphCallback = true;
    // 切分当前段落为子段
    this.currentSubSegments = this.splitText(para);
    this.currentSubIdx = 0;
    this.playCurrentSubSegment();
  }

  /**
   * 分段：按句末标点和换行切分，每段不超过 MAX_SUB_LEN
   */
  private splitText(text: string): TtsSubSegment[] {
    const result: TtsSubSegment[] = [];
    let buffer = '';
    let segIdx = 0;

    const flush = () => {
      const trimmed = buffer.trim();
      if (trimmed.length > 0) {
        result.push({ text: trimmed, index: segIdx++ });
      }
      buffer = '';
    };

    for (let i = 0; i < text.length; i++) {
      const ch = text[i];
      buffer += ch;
      if (ch === '。' || ch === '？' || ch === '！' || ch === '…' || ch === '\n') {
        if (buffer.length >= 20) {
          flush();
        }
      }
      if (buffer.length >= TtsService.MAX_SUB_LEN) {
        flush();
      }
    }
    flush();
    return result;
  }

  /**
   * 播放当前子段
   */
  private playCurrentSubSegment(): void {
    if (this.currentSubIdx >= this.currentSubSegments.length) {
      // 当前段落所有子段播完，进入下一段落
      this.currentParagraphIdx++;
      setTimeout(() => {
        if (!this.userStopped) {
          this.playParagraph(this.currentParagraphIdx);
        }
      }, 100);
      return;
    }
    if (!this.engine) return;

    const seg = this.currentSubSegments[this.currentSubIdx];
    this.requestId = `tts_${Date.now()}_${this.currentParagraphIdx}_${seg.index}`;
    const speakParams: textToSpeech.SpeakParams = {
      requestId: this.requestId
    };

    // 保底：若 onStart 未触发，200ms 后主动回调段落变化
    if (this.needParagraphCallback) {
      setTimeout(() => {
        if (this.needParagraphCallback) {
          this.needParagraphCallback = false;
          if (this.callback && this.callback.onParagraphChange) {
            const para = this.paragraphs[this.currentParagraphIdx] || '';
            this.callback.onParagraphChange(this.currentParagraphIdx, this.paragraphs.length, para);
          }
        }
      }, 200);
    }

    try {
      this.engine.speak(seg.text, speakParams);
      this.setState(TtsState.PLAYING);
      if (this.callback && this.callback.onSubSegmentChange) {
        this.callback.onSubSegmentChange(this.currentParagraphIdx, seg.index, this.currentSubSegments.length, seg.text);
      }
    } catch (e) {
      Logger.error(TtsService.TAG, `speak failed: ${JSON.stringify(e)}`);
    }
  }

  /**
   * 当前子段播放完成，自动播放下一子段
   */
  private onSubSegmentComplete(): void {
    if (this.userStopped) return;
    this.currentSubIdx++;
    setTimeout(() => {
      if (!this.userStopped) {
        this.playCurrentSubSegment();
      }
    }, 50);
  }

  /**
   * 暂停
   */
  pause(): void {
    if (this.state !== TtsState.PLAYING) return;
    this.userStopped = true;
    this.stopInternal();
    this.setState(TtsState.PAUSED);
  }

  /**
   * 从暂停恢复：重新播放当前子段
   */
  resume(): void {
    if (this.state !== TtsState.PAUSED) return;
    this.userStopped = false;
    this.playCurrentSubSegment();
  }

  /**
   * 停止并清空队列
   */
  stop(): void {
    this.userStopped = true;
    this.stopInternal();
    this.paragraphs = [];
    this.currentParagraphIdx = 0;
    this.currentSubSegments = [];
    this.currentSubIdx = 0;
    this.needParagraphCallback = false;
    if (this.state !== TtsState.READY) {
      this.setState(TtsState.READY);
    }
  }

  private stopInternal(): void {
    if (this.engine) {
      try { this.engine.stop(); } catch (e) {}
    }
  }

  /**
   * 上一段（段落级）
   */
  prevParagraph(): void {
    if (this.currentParagraphIdx > 0) {
      this.stopInternal();
      this.userStopped = false;
      this.playParagraph(this.currentParagraphIdx - 1);
    }
  }

  /**
   * 下一段（段落级）
   */
  nextParagraph(): void {
    if (this.currentParagraphIdx < this.paragraphs.length - 1) {
      this.stopInternal();
      this.userStopped = false;
      this.playParagraph(this.currentParagraphIdx + 1);
    }
  }

  /**
   * 跳转到指定段落（用于点击正文段落时跳转朗读）
   */
  seekParagraph(idx: number): void {
    if (idx < 0 || idx >= this.paragraphs.length) return;
    this.stopInternal();
    this.userStopped = false;
    this.playParagraph(idx);
  }

  private setState(state: TtsState): void {
    this.state = state;
    if (this.callback && this.callback.onStateChange) {
      this.callback.onStateChange(state);
    }
  }

  /**
   * 销毁引擎
   */
  shutdown(): void {
    this.stop();
    if (this.engine) {
      try { this.engine.shutdown(); } catch (e) {}
      this.engine = null;
    }
    this.ready = false;
    this.initStarted = false;
    TtsService.instance = null;
  }
}
