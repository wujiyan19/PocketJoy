/**
 * 消消乐（Match3）—— ViewModel 层
 *
 * 持有 UI 状态（@ObservedV2 + @Trace），编排规则(Model) + 持久化。
 * View 只与它交互，不接触 Model 类型。
 */
import { GameStatus } from '../common/GameConstants';
import { ContinuationValidation as V } from '../common/GameSessionTransfer';
import { GameDataManager } from '../model/GameData';
import { GameLifecycleObserver } from '../common/GameLifecycleBus';
import { Match3Rules, Match3ChainPlan, Match3Special, Match3StepResult } from '../model/game/Match3Model';
import { RandomSource, RealRandom, SeededRandom } from '../model/game/RandomSource';
import {
  canSafelyContinueDaily,
  DAILY_CONTINUATION_UNSUPPORTED,
  DailyChallengeContinuation,
  DailyChallengeSpec,
  parseDailyContinuation,
  serializeDailyContinuation
} from '../common/DailyChallenge';
import { Haptics } from '../common/Haptics';
import { GameSoundEvent, gameSound } from '../common/GameSound';
import { LocalGameSave } from '../common/LocalGameSave';

const GAME_ID = 'match3';
const MAX_MOVES = 30;
const CASCADE_STEP_MS = 180;
const HINT_IDLE_MS = 5000;


interface Match3ContinuationState {
  version: number;
  board: number[][];
  specials?: number[][];
  score: number;
  highScore: number;
  movesLeft: number;
  status: GameStatus;
  selectedRow: number;
  selectedCol: number;
  dailyChallenge?: DailyChallengeContinuation;
}

@ObservedV2
export class Match3ViewModel implements GameLifecycleObserver {
  @Trace board: number[][] = [];
  @Trace specials: number[][] = [];
  @Trace score: number = 0;
  @Trace highScore: number = 0;
  @Trace movesLeft: number = MAX_MOVES;
  @Trace status: GameStatus = GameStatus.PLAYING;
  @Trace selectedRow: number = -1;
  @Trace selectedCol: number = -1;
  @Trace comboLevel: number = 0;
  @Trace animating: boolean = false;
  @Trace hintCells: number[] = [];
  @Trace confirmExit: boolean = false;
  @Trace resumePending: boolean = false;
  @Trace dailyChallengeDate: string = '';
  @Trace dailyTargetScore: number = 0;
  @Trace dailyChallengeCompleted: boolean = false;
  private savedGameRevision: number = GameDataManager.getSavedGameRevision();

  private rules: Match3Rules = new Match3Rules();
  private rng: RandomSource;
  private baseRng: RandomSource;
  private dailyChallengeSpec: DailyChallengeSpec | null = null;
  private cascadeTimer: number = -1;
  private hintTimer: number = -1;
  private pendingPlan: Match3ChainPlan | null = null;
  private pendingStepIndex: number = 0;
  private pendingScoreBase: number = 0;

  constructor(rng?: RandomSource) {
    this.rng = rng ?? new RealRandom();
    this.baseRng = this.rng;
    this.highScore = GameDataManager.getGameById(GAME_ID)?.highScore ?? 0;
    this.specials = this.rules.emptySpecials();
  }

  rows(): number { return this.rules.getRows(); }
  cols(): number { return this.rules.getCols(); }

  private clearTimers(): void {
    if (this.cascadeTimer !== -1) {
      clearTimeout(this.cascadeTimer);
      this.cascadeTimer = -1;
    }
    if (this.hintTimer !== -1) {
      clearTimeout(this.hintTimer);
      this.hintTimer = -1;
    }
  }

  private clearHintTimer(): void {
    if (this.hintTimer !== -1) {
      clearTimeout(this.hintTimer);
      this.hintTimer = -1;
    }
  }

  private scheduleHint(): void {
    this.clearHintTimer();
    if (this.status === GameStatus.PLAYING && !this.confirmExit && !this.resumePending && !this.animating) {
      this.hintTimer = setTimeout(() => {
        this.hintTimer = -1;
        this.showHint();
      }, HINT_IDLE_MS);
    }
  }

  showHint(): void {
    this.clearHintTimer();
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending || this.animating) { return; }
    this.hintCells = this.rules.findHintMove(this.board, this.specials);
  }

  isHinted(row: number, col: number): boolean {
    if (this.hintCells.length !== 4) { return false; }
    return (this.hintCells[0] === row && this.hintCells[1] === col) ||
      (this.hintCells[2] === row && this.hintCells[3] === col);
  }

  specialAt(row: number, col: number): number {
    if (row < 0 || row >= this.specials.length || col < 0 || col >= this.specials[row].length) {
      return Match3Special.NONE;
    }
    return this.specials[row][col];
  }

  private finishTurn(): void {
    if (this.score > this.highScore) {
      this.highScore = this.score;
    }
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    if (spec !== null && this.dailyChallengeDate === spec.dateKey &&
      !this.dailyChallengeCompleted && this.score >= this.dailyTargetScore) {
      this.dailyChallengeCompleted = true;
      GameDataManager.recordDailyChallengeCompleted(spec.dateKey, this.score);
      GameDataManager.flushNow();
    }
    if (this.movesLeft === 0) {
      this.clearTimers();
      this.hintCells = [];
      gameSound.play(GAME_ID, GameSoundEvent.DRAW);
      this.status = GameStatus.OVER;
      if (this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0) {
        LocalGameSave.clear(GAME_ID, this.savedGameRevision);
      }
      GameDataManager.updateHighScore(GAME_ID, this.score);
    } else {
      this.scheduleHint();
    }
  }

  private settlePendingCascade(): void {
    if (this.pendingPlan === null) { return; }
    if (this.cascadeTimer !== -1) {
      clearTimeout(this.cascadeTimer);
      this.cascadeTimer = -1;
    }
    const plan: Match3ChainPlan = this.pendingPlan;
    this.pendingPlan = null;
    this.pendingStepIndex = 0;
    this.animating = false;
    this.board = plan.finalBoard;
    this.specials = plan.finalSpecials;
    this.score = this.pendingScoreBase + plan.totalGained;
    this.comboLevel = 0;
    this.finishTurn();
  }

  private advanceCascade(): void {
    if (this.pendingPlan === null) {
      this.animating = false;
      return;
    }
    const plan: Match3ChainPlan = this.pendingPlan;
    this.pendingStepIndex++;
    if (this.pendingStepIndex < plan.steps.length) {
      const step: Match3StepResult = plan.steps[this.pendingStepIndex];
      this.board = step.board;
      this.specials = step.specials;
      this.score += step.points;
      this.comboLevel = step.chainLevel;
      if (this.score > this.highScore) { this.highScore = this.score; }
      gameSound.play(GAME_ID, GameSoundEvent.REWARD);
      this.cascadeTimer = setTimeout(() => {
        this.cascadeTimer = -1;
        this.advanceCascade();
      }, CASCADE_STEP_MS);
    } else {
      this.pendingPlan = null;
      this.pendingStepIndex = 0;
      this.animating = false;
      this.board = plan.finalBoard;
      this.specials = plan.finalSpecials;
      this.score = this.pendingScoreBase + plan.totalGained;
      this.finishTurn();
    }
  }

  startDailyChallenge(spec: DailyChallengeSpec): void {
    this.dailyChallengeSpec = spec;
    this.startGame(true);
  }

  /** 开局：生成棋盘、重置指标、记录最近游玩 */
  startGame(keepDaily?: boolean): void {
    gameSound.stop(GAME_ID);
    const stayDaily: boolean = keepDaily !== undefined ? keepDaily : this.dailyChallengeSpec !== null;
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    if (stayDaily && spec !== null) {
      this.rng = new SeededRandom(spec.seed);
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
    this.clearTimers();
    this.pendingPlan = null;
    this.pendingStepIndex = 0;
    this.animating = false;
    this.comboLevel = 0;
    this.hintCells = [];
    this.settleCurrentScore();
    this.confirmExit = false;
    this.resumePending = false;
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    if (this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0) {
      LocalGameSave.clear(GAME_ID, this.savedGameRevision);
    }
    GameDataManager.recordGameStarted(GAME_ID);
    this.board = this.rules.generateBoard(this.rng);
    this.specials = this.rules.emptySpecials();
    this.score = 0;
    this.movesLeft = MAX_MOVES;
    this.status = GameStatus.PLAYING;
    this.selectedRow = -1;
    this.selectedCol = -1;
    this.scheduleHint();
  }

  /** 点击宝石处理：选中/取消选中/不相邻转移/相邻交换 */
  onGemClick(row: number, col: number): void {
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending) { return; }

    // 无选中：选中当前
    if (this.selectedRow === -1) {
      this.selectedRow = row;
      this.selectedCol = col;
      Haptics.tap();
      return;
    }

    // 点击同一宝石：取消选中
    if (this.selectedRow === row && this.selectedCol === col) {
      this.selectedRow = -1;
      this.selectedCol = -1;
      return;
    }

    // 相邻：尝试交换
    if (this.rules.isAdjacent(this.selectedRow, this.selectedCol, row, col)) {
      this.trySwap(this.selectedRow, this.selectedCol, row, col);
      this.selectedRow = -1;
      this.selectedCol = -1;
      return;
    }

    // 不相邻：转移选中
    this.selectedRow = row;
    this.selectedCol = col;
    Haptics.tap();
  }

  /** 执行相邻交换：有效则消除+连锁+扣步，无效则回退 */
  slideFrom(row: number, col: number, dx: number, dy: number): void {
    const r: number = row + dy;
    const c: number = col + dx;
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending || r < 0 || r >= this.board.length || c < 0 || c >= this.board[r].length ||
      !this.rules.isAdjacent(row, col, r, c)) { return; }
    this.selectedRow = -1;
    this.selectedCol = -1;
    this.trySwap(row, col, r, c);
  }

  private trySwap(r1: number, c1: number, r2: number, c2: number): void {
    this.settlePendingCascade();
    this.hintCells = [];
    this.clearHintTimer();
    const plan: Match3ChainPlan | null = this.rules.planSwap(this.board, this.specials, r1, c1, r2, c2, this.rng);

    if (plan === null) {
      gameSound.play(GAME_ID, GameSoundEvent.ERROR);
      // 无连线：回退（棋盘不变，不扣步数）
      this.scheduleHint();
      return;
    }

    // 有效交换：立即扣步并发出反馈音
    Haptics.tap();
    this.movesLeft--;
    gameSound.play(GAME_ID, GameSoundEvent.REWARD);

    if (plan.steps.length <= 1) {
      this.board = plan.finalBoard;
      this.specials = plan.finalSpecials;
      this.score += plan.totalGained;
      this.comboLevel = plan.steps.length;
      this.finishTurn();
      return;
    }

    this.pendingPlan = plan;
    this.pendingStepIndex = 0;
    this.pendingScoreBase = this.score;
    const first: Match3StepResult = plan.steps[0];
    this.board = first.board;
    this.specials = first.specials;
    this.score += first.points;
    this.comboLevel = first.chainLevel;
    this.animating = true;
    if (this.score > this.highScore) {
      this.highScore = this.score;
    }
    this.cascadeTimer = setTimeout(() => {
      this.cascadeTimer = -1;
      this.advanceCascade();
    }, CASCADE_STEP_MS);
  }

  /** 判断宝石是否选中 */
  isSelected(row: number, col: number): boolean {
    return this.selectedRow === row && this.selectedCol === col;
  }

  /** 获取宝石类型（供 View 渲染） */
  gemType(row: number, col: number): number {
    return this.board[row][col];
  }

  /** 结算当前对局分数（max 语义幂等） */
  private settleCurrentScore(): void {
    if (this.resumePending || this.savedGameRevision !== GameDataManager.getSavedGameRevision()) { return; }
    if (this.score > 0) { GameDataManager.updateHighScore(GAME_ID, this.score); }
  }

  /** 切后台：结算当前分并自动保存 */
  onAppHidden(): void {
    gameSound.stop(GAME_ID);
    this.settlePendingCascade();
    this.clearTimers();
    this.settleCurrentScore();
    if (this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0) {
      LocalGameSave.persist(GAME_ID, this.hasProgress(), this.status === GameStatus.OVER,
        this.savedGameRevision, this.resumePending, () => this.exportContinuation(), true);
    }
  }

  onAppShown(): void {
    this.scheduleHint();
  }

  /** 系统侧滑返回转发 */
  onBackRequested(): boolean {
    return this.requestBack();
  }

  /** 页面返回按钮与系统侧滑共用：进行中弹确认，其余放行 */
  requestBack(): boolean {
    if (this.resumePending) { return false; }
    if (!GameDataManager.getSetting('confirmExitEnabled', true)) { return false; }
    if (this.status === GameStatus.PLAYING) {
      gameSound.stop(GAME_ID);
      this.settlePendingCascade();
      this.clearTimers();
      this.confirmExit = true;
      return true;
    }
    return false;
  }

  dismissExitConfirm(): void {
    this.confirmExit = false;
    this.scheduleHint();
  }

  /** 页面销毁：结算当前分 */
  dispose(): void {
    this.settlePendingCascade();
    this.clearTimers();
    this.settleCurrentScore();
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
    this.clearTimers();
    this.resumePending = true;
    return true;
  }

  continueSavedGame(): void {
    this.resumePending = false;
    this.scheduleHint();
  }

  willSaveOnExit(): boolean {
    return this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0 &&
      !this.resumePending && this.savedGameRevision === GameDataManager.getSavedGameRevision() &&
      this.status !== GameStatus.OVER && this.hasProgress() && LocalGameSave.canSaveLocally(GAME_ID);
  }

  hasProgress(): boolean { return this.status !== GameStatus.OVER && this.movesLeft < MAX_MOVES; }

  continuationGameId(): string { return GAME_ID; }

  /** Capture only game data; exporting never pauses or mutates the source game. */
  exportContinuation(): string {
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    const isDaily: boolean = spec !== null || this.dailyChallengeDate.length > 0;
    if (isDaily) {
      if (spec === null || !canSafelyContinueDaily(GAME_ID, spec)) {
        throw new Error(DAILY_CONTINUATION_UNSUPPORTED);
      }
    }
    const settledBoard: number[][] = this.pendingPlan !== null ? this.pendingPlan.finalBoard : this.board;
    const settledSpecials: number[][] = this.pendingPlan !== null ? this.pendingPlan.finalSpecials : this.specials;
    const settledScore: number = this.pendingPlan !== null ? this.pendingScoreBase + this.pendingPlan.totalGained : this.score;
    const settledHigh: number = Math.max(this.highScore, settledScore);
    const settledStatus: GameStatus = this.pendingPlan !== null && this.movesLeft === 0 ? GameStatus.OVER : this.status;

    const state: Match3ContinuationState = {
      version: 1,
      board: settledBoard,
      specials: settledSpecials,
      score: settledScore,
      highScore: settledHigh,
      movesLeft: this.movesLeft,
      status: settledStatus,
      selectedRow: this.selectedRow,
      selectedCol: this.selectedCol,
      dailyChallenge: isDaily ? serializeDailyContinuation(spec, this.rng) : undefined
    };
    return JSON.stringify(state);
  }

  /** Validate completely before replacing a running game. Rebuild observed class instances. */
  importContinuation(payload: string, allowDaily: boolean = true): boolean {
    try {
      if (payload.length > 65536) { return false; }
      const s: Match3ContinuationState = JSON.parse(payload) as Match3ContinuationState;
      if (s === null || s.version !== 1 || !V.integer(s.score) ||
          !V.integer(s.highScore) ||
          !V.integer(s.movesLeft) ||
          (s.status !== GameStatus.PLAYING && s.status !== GameStatus.PAUSED && s.status !== GameStatus.OVER && s.status !== GameStatus.IDLE) ||
          !V.integer(s.selectedRow, -1) ||
          !V.integer(s.selectedCol, -1)) { return false; }
      let dailySpec: DailyChallengeSpec | null = null;
      if (s.dailyChallenge !== undefined) {
        if (!allowDaily) { return false; }
        dailySpec = parseDailyContinuation(GAME_ID, s.dailyChallenge);
        if (dailySpec === null) { return false; }
      }
      if (!V.matrix(s.board, 8, 8, 0, 5) || s.movesLeft > MAX_MOVES ||
          !V.integer(s.selectedRow, -1, 7) || !V.integer(s.selectedCol, -1, 7) ||
          (s.selectedRow === -1) !== (s.selectedCol === -1)) { return false; }
      if (s.specials !== undefined && !V.matrix(s.specials, 8, 8, 0, 4)) { return false; }

      this.clearTimers();
      this.pendingPlan = null;
      this.pendingStepIndex = 0;
      this.animating = false;
      this.comboLevel = 0;
      this.hintCells = [];
      this.board = s.board;
      this.specials = s.specials !== undefined ? s.specials : this.rules.emptySpecials();
      this.score = s.score;
      this.highScore = Math.max(s.highScore, GameDataManager.getGameById(GAME_ID)?.highScore ?? 0);
      GameDataManager.updateHighScore(GAME_ID, this.highScore);
      this.movesLeft = s.movesLeft;
      this.status = s.status;
      this.selectedRow = s.selectedRow;
      this.selectedCol = s.selectedCol;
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
      this.confirmExit = false;
      this.resumePending = false;
      this.savedGameRevision = GameDataManager.getSavedGameRevision();
      this.scheduleHint();

      return true;
    } catch (e) {
      return false;
    }
  }
}
