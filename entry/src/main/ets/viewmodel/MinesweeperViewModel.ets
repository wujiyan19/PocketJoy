/**
 * 扫雷 —— ViewModel 层
 *
 * 持有 UI 状态（@ObservedV2 + @Trace），编排规则(Model) + 计时 + 持久化。
 * 本游戏无暂停玩法：status 只有 进行中(PLAYING) ⇄ 已结束(OVER)；
 * 胜负结果（gameResult）与 status 正交，单独持有。
 * View 只与它交互，不接触 Model 类型。
 */
import { GameDifficulty, GameStatus } from '../common/GameConstants';
import { GameDataManager } from '../model/GameData';
import { GameLifecycleObserver } from '../common/GameLifecycleBus';
import { MinesweeperRules, RevealResult } from '../model/game/MinesweeperModel';
import { RandomSource, RealRandom, SeededRandom } from '../model/game/RandomSource';
import {
  canSafelyContinueDaily,
  DAILY_CONTINUATION_UNSUPPORTED,
  DailyChallengeContinuation,
  DailyChallengeSpec,
  parseDailyContinuation,
  serializeDailyContinuation
} from '../common/DailyChallenge';
import {
  defaultMinesweeperMineCount,
  minesweeperBoardSize,
  MinesweeperValidationResult,
  validateMinesweeperPayload
} from '../model/GameSnapshotValidator';
import { GameSoundEvent, gameSound } from '../common/GameSound';
import { LocalGameSave } from '../common/LocalGameSave';

const GAME_ID = 'minesweeper';


interface MinesweeperContinuationState {
  version: number;
  rows?: number;
  cols?: number;
  mineCount?: number;
  board: number[][];
  revealed: boolean[][];
  flagged: boolean[][];
  status: GameStatus;
  flagCount: number;
  difficulty: GameDifficulty;
  elapsed: number;
  gameResult: boolean;
  timerRunning: boolean;
  minesPlaced: boolean;
  dailyChallenge?: DailyChallengeContinuation;
}

@ObservedV2
export class MinesweeperViewModel implements GameLifecycleObserver {
  @Trace board: number[][] = [];
  @Trace revealed: boolean[][] = [];
  @Trace flagged: boolean[][] = [];
  @Trace status: GameStatus = GameStatus.PLAYING;
  @Trace flagCount: number = 0;
  @Trace difficulty: GameDifficulty = GameDataManager.getInitialDifficulty(GAME_ID);
  @Trace rowCount: number = 12;
  @Trace colCount: number = 12;
  @Trace mineCount: number = 24;
  @Trace elapsed: number = 0;
  @Trace gameResult: boolean = false;
  /** 退出确认弹窗显隐（F2：对局中返回需确认） */
  @Trace confirmExit: boolean = false;
  @Trace resumePending: boolean = false;
  @Trace dailyChallengeDate: string = '';
  @Trace dailyTargetScore: number = 0;
  @Trace dailyChallengeCompleted: boolean = false;
  private savedGameRevision: number = GameDataManager.getSavedGameRevision();

  private rules: MinesweeperRules = new MinesweeperRules(12, 12);
  private rng: RandomSource;
  private baseRng: RandomSource;
  private dailyChallengeSpec: DailyChallengeSpec | null = null;
  private timer: number = -1;
  private startTime: number = 0;
  private elapsedTimeMs: number = 0;
  private appVisible: boolean = true;
  /** 计时是否已启动且尚未结束 */
  private timerRunning: boolean = false;
  private minesPlaced: boolean = false;

  constructor(rng?: RandomSource) {
    this.rng = rng ?? new RealRandom();
    this.baseRng = this.rng;
    this.rowCount = minesweeperBoardSize(this.difficulty);
    this.colCount = this.rowCount;
    this.mineCount = defaultMinesweeperMineCount(this.difficulty);
    this.rules = new MinesweeperRules(this.rowCount, this.colCount);
  }

  rows(): number { return this.rowCount; }
  cols(): number { return this.colCount; }

  getMineCount(): number {
    return this.mineCount;
  }

  changeDifficulty(d: GameDifficulty): void {
    if (this.resumePending || this.dailyChallengeSpec !== null || this.dailyChallengeDate.length > 0) { return; }
    GameDataManager.rememberGameDifficulty(GAME_ID, d);
    if (this.difficulty === d) { return; }
    this.difficulty = d;
    this.startGame();
  }

  startDailyChallenge(spec: DailyChallengeSpec): void {
    this.dailyChallengeSpec = spec;
    this.newGame(true);
  }

  newGame(keepDaily?: boolean): void {
    gameSound.stop(GAME_ID);
    const stayDaily: boolean = keepDaily !== undefined ? keepDaily : this.dailyChallengeSpec !== null;
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    if (stayDaily && spec !== null) {
      this.rng = new SeededRandom(spec.seed);
      this.difficulty = spec.difficulty;
      this.dailyChallengeDate = spec.dateKey;
      this.dailyTargetScore = spec.targetScore;
      this.dailyChallengeCompleted = GameDataManager.isDailyChallengeCompleted(spec.dateKey);
    } else {
      this.dailyChallengeSpec = null;
      this.dailyChallengeDate = '';
      this.dailyTargetScore = 0;
      this.dailyChallengeCompleted = false;
      this.rng = this.baseRng;
    }
    this.confirmExit = false;
    this.resumePending = false;
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    if (this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0) {
      LocalGameSave.clear(GAME_ID, this.savedGameRevision);
    }
    GameDataManager.recordGameStarted(GAME_ID);
    this.rowCount = minesweeperBoardSize(this.difficulty);
    this.colCount = this.rowCount;
    this.mineCount = defaultMinesweeperMineCount(this.difficulty);
    this.rules = new MinesweeperRules(this.rowCount, this.colCount);
    this.board = this.rules.emptyBoard();
    this.revealed = this.rules.emptyBool();
    this.flagged = this.rules.emptyBool();
    this.status = GameStatus.PLAYING;
    this.flagCount = 0;
    this.elapsed = 0;
    this.elapsedTimeMs = 0;
    // 雷与计时都推迟到首次点击，保证首点安全
    this.minesPlaced = false;
    this.timerRunning = false;
    this.stopTimer();
  }

  startGame(): void {
    gameSound.stop(GAME_ID);
    this.newGame(this.dailyChallengeSpec !== null || this.dailyChallengeDate.length > 0);
  }

  private stopTimer(): void {
    if (this.timer !== -1) {
      clearInterval(this.timer);
      this.timer = -1;
    }
  }

  /** 首次揭开时启动计时 */
  private startTimer(): void {
    this.stopTimer();
    this.timerRunning = true;
    this.resumeTimer();
  }

  /** 切后台：暂停计时并清理定时器，避免后台虚增用时（影响「用时越短分越高」） */
  pauseTimer(): void {
    if (!this.timerRunning || this.timer === -1) { return; }
    this.elapsedTimeMs += Date.now() - this.startTime;
    this.elapsed = Math.floor(this.elapsedTimeMs / 1000);
    this.stopTimer();
  }

  /** 可见且没有退出确认时恢复计时，保留暂停前不足一秒的时间。 */
  resumeTimer(): void {
    if (!this.timerRunning || this.timer !== -1 || !this.appVisible || this.confirmExit || this.resumePending ||
        this.status !== GameStatus.PLAYING) { return; }
    this.startTime = Date.now();
    this.timer = setInterval(() => {
      if (this.status === GameStatus.PLAYING) {
        this.elapsed = Math.floor((this.elapsedTimeMs + Date.now() - this.startTime) / 1000);
      }
    }, 1000);
  }

  /**
   * 切后台（GameLifecycleBus：UIAbility.onBackground）：暂停计时。
   * 注意：页面 onPageHide() 仅对 @Entry 生效，本应用游戏页是 @ComponentV2，
   * 原有的 onPageHide/onPageShow 钩子从未被调用——后台计时虚增曾长期存在，
   * 直接破坏「用时越短分越高」的得分口径。
   */
  onAppHidden(): void {
    gameSound.stop(GAME_ID); this.appVisible = false; this.pauseTimer();
    if (this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0) {
      LocalGameSave.persist(GAME_ID, this.hasProgress(), this.status === GameStatus.OVER,
        this.savedGameRevision, this.resumePending, () => this.exportContinuation(), true);
    }
  }
  onAppShown(): void { this.appVisible = true; this.resumeTimer(); }

  /** 系统侧滑返回转发（NavDestination.onBackPressed）。进行中弹确认并拦截 */
  onBackRequested(): boolean {
    return this.requestBack();
  }

  /** 页面返回按钮与系统侧滑共用：进行中弹确认，其余放行 */
  requestBack(): boolean {
    if (this.resumePending) { return false; }
    if (!GameDataManager.getSetting('confirmExitEnabled', true)) { return false; }
    if (this.status === GameStatus.PLAYING) {
      this.pauseTimer();
      gameSound.stop(GAME_ID); this.confirmExit = true;
      return true;
    }
    return false;
  }

  dismissExitConfirm(): void {
    this.confirmExit = false;
    this.resumeTimer();
  }

  private inBounds(r: number, c: number): boolean {
    return r >= 0 && r < this.board.length && c >= 0 && c < this.board[r].length;
  }

  reveal(r: number, c: number): void {
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending || !this.inBounds(r, c) || this.revealed[r][c] || this.flagged[r][c]) { return; }
    if (!this.minesPlaced) {
      this.board = this.rules.placeMines(this.board, this.getMineCount(), r, c, this.rng);
      this.minesPlaced = true;
      this.startTimer();
    }
    const result: RevealResult = this.rules.reveal(this.board, this.revealed, this.flagged, r, c);
    this.revealed = result.revealed;
    if (result.hitMine) { this.gameOver(false); return; }
    if (this.rules.allSafeRevealed(this.board, this.revealed)) { this.gameOver(true); }
    else { gameSound.play(GAME_ID); }
  }

  chord(r: number, c: number): void {
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending || !this.inBounds(r, c)) { return; }
    const result: RevealResult | null = this.rules.chord(this.board, this.revealed, this.flagged, r, c);
    if (result === null) { return; }
    this.revealed = result.revealed;
    if (result.hitMine) { this.gameOver(false); return; }
    if (this.rules.allSafeRevealed(this.board, this.revealed)) { this.gameOver(true); }
    else { gameSound.play(GAME_ID); }
  }

  toggleFlag(r: number, c: number): void {
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending || !this.inBounds(r, c) || this.revealed[r][c]) { return; }
    this.flagged = this.rules.toggleFlag(this.revealed, this.flagged, r, c);
    this.flagCount = this.rules.countFlags(this.flagged);
    gameSound.play(GAME_ID);
  }

  private gameOver(won: boolean): void {
    gameSound.play(GAME_ID, won ? GameSoundEvent.WIN : GameSoundEvent.LOSE);
    this.pauseTimer();
    this.status = GameStatus.OVER;
    this.timerRunning = false;
    this.stopTimer();
    this.gameResult = won;
    if (!won) {
      this.revealed = this.rules.revealAllMines(this.board, this.revealed);
    }
    if (this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0) {
      LocalGameSave.clear(GAME_ID, this.savedGameRevision);
    }
    if (won) {
      // 用时越短得分越高
      const score = Math.max(1, 1000 - this.elapsed * 5);
      GameDataManager.updateHighScore(GAME_ID, score);
      const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
      if (spec !== null && this.dailyChallengeDate === spec.dateKey &&
        this.difficulty === spec.difficulty &&
        this.rowCount === minesweeperBoardSize(spec.difficulty) &&
        this.colCount === this.rowCount &&
        this.mineCount === defaultMinesweeperMineCount(spec.difficulty) &&
        !this.dailyChallengeCompleted) {
        this.dailyChallengeCompleted = true;
        GameDataManager.recordDailyChallengeCompleted(spec.dateKey, score);
        GameDataManager.flushNow();
      }
    }
  }

  // —— 供 View 渲染的只读查询 ——
  isRevealed(r: number, c: number): boolean { return this.inBounds(r, c) && this.revealed[r][c]; }
  isFlagged(r: number, c: number): boolean { return this.inBounds(r, c) && this.flagged[r][c]; }
  isWrongFlag(r: number, c: number): boolean {
    return this.inBounds(r, c) && this.status === GameStatus.OVER && !this.gameResult && this.flagged[r][c] && this.board[r][c] !== -1;
  }
  isMine(r: number, c: number): boolean { return this.inBounds(r, c) && this.board[r][c] === -1; }
  cellValue(r: number, c: number): number { return this.inBounds(r, c) ? this.board[r][c] : 0; }

  dispose(): void {
    this.stopTimer();
    if (this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0) {
      LocalGameSave.persist(GAME_ID, this.hasProgress(), this.status === GameStatus.OVER,
        this.savedGameRevision, this.resumePending, () => this.exportContinuation(), true);
    }
  }

  isPlayTimeActive(): boolean { return this.status === GameStatus.PLAYING && !this.confirmExit && !this.resumePending; }

  offerSavedGame(): boolean {
    const payload: string = GameDataManager.getSavedGame(GAME_ID);
    if (payload.length === 0) { return false; }
    if (!this.importContinuation(payload, false) || this.status === GameStatus.OVER) {
      LocalGameSave.clear(GAME_ID, GameDataManager.getSavedGameRevision());
      return false;
    }
    this.stopTimer();
    this.resumePending = true;
    return true;
  }

  continueSavedGame(): void {
    if (!this.resumePending) { return; }
    this.resumePending = false;
    if (this.timerRunning && this.status === GameStatus.PLAYING) { this.resumeTimer(); }
  }

  willSaveOnExit(): boolean {
    return this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0 &&
      !this.resumePending && this.savedGameRevision === GameDataManager.getSavedGameRevision() &&
      this.status !== GameStatus.OVER && this.hasProgress() && LocalGameSave.canSaveLocally(GAME_ID);
  }

  hasProgress(): boolean { return this.status !== GameStatus.OVER && (this.elapsed > 0 || this.flagCount > 0 || this.revealed.some((row: boolean[]) => row.some((value: boolean) => value))); }

  continuationGameId(): string { return GAME_ID; }

  /** Capture only game data; exporting never pauses or mutates the source game. */
  exportContinuation(): string {
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    const isDaily: boolean = spec !== null || this.dailyChallengeDate.length > 0;
    if (isDaily) {
      if (spec === null || !canSafelyContinueDaily(GAME_ID, spec) ||
        this.difficulty !== spec.difficulty ||
        this.rowCount !== minesweeperBoardSize(spec.difficulty) ||
        this.colCount !== this.rowCount ||
        this.mineCount !== defaultMinesweeperMineCount(spec.difficulty)) {
        throw new Error(DAILY_CONTINUATION_UNSUPPORTED);
      }
    }

    const state: MinesweeperContinuationState = {
      version: 1,
      rows: this.rowCount,
      cols: this.colCount,
      mineCount: this.mineCount,
      board: this.board,
      revealed: this.revealed,
      flagged: this.flagged,
      status: this.status,
      flagCount: this.flagCount,
      difficulty: this.difficulty,
      elapsed: this.timer !== -1 ? Math.floor((this.elapsedTimeMs + Date.now() - this.startTime) / 1000) : this.elapsed,
      gameResult: this.gameResult,
      timerRunning: this.timerRunning,
      minesPlaced: this.minesPlaced,
      dailyChallenge: isDaily ? serializeDailyContinuation(spec, this.rng) : undefined
    };
    return JSON.stringify(state);
  }

  /** Validate completely before replacing a running game. Rebuild observed class instances. */
  importContinuation(payload: string, allowDaily: boolean = true): boolean {
    const checked: MinesweeperValidationResult = validateMinesweeperPayload(payload, allowDaily, false, 65536);
    if (!checked.valid) { return false; }
    try {
      const s: MinesweeperContinuationState = JSON.parse(payload) as MinesweeperContinuationState;
      const nextRules: MinesweeperRules = new MinesweeperRules(checked.rows, checked.cols);
      this.stopTimer();
      this.rowCount = checked.rows;
      this.colCount = checked.cols;
      this.mineCount = checked.mineCount;
      this.rules = nextRules;
      this.board = s.board;
      this.revealed = s.revealed;
      this.flagged = s.flagged;
      this.status = s.status;
      this.flagCount = s.flagCount;
      this.difficulty = s.difficulty;
      const dailySpec: DailyChallengeSpec | null = checked.dailySpec;
      if (dailySpec !== null) {
        this.dailyChallengeSpec = dailySpec;
        this.dailyChallengeDate = dailySpec.dateKey;
        this.dailyTargetScore = dailySpec.targetScore;
        this.dailyChallengeCompleted = GameDataManager.isDailyChallengeCompleted(dailySpec.dateKey);
        const dailyInfo: DailyChallengeContinuation = s.dailyChallenge as DailyChallengeContinuation;
        this.rng = new SeededRandom(dailyInfo.rngState !== undefined ? dailyInfo.rngState : dailySpec.seed);
      } else {
        this.dailyChallengeSpec = null;
        this.dailyChallengeDate = '';
        this.dailyTargetScore = 0;
        this.dailyChallengeCompleted = false;
        this.rng = this.baseRng;
      }
      this.elapsed = s.elapsed;
      this.elapsedTimeMs = s.elapsed * 1000;
      this.gameResult = s.gameResult;
      this.timerRunning = s.timerRunning;
      this.minesPlaced = s.minesPlaced;
      this.confirmExit = false;
      this.resumePending = false;
      this.savedGameRevision = GameDataManager.getSavedGameRevision();
      if (this.timerRunning && this.status === GameStatus.PLAYING) { this.resumeTimer(); }
      return true;
    } catch (e) {
      return false;
    }
  }
}
