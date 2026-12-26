/**
 * 数独 —— ViewModel 层
 *
 * 持有 UI 状态（@ObservedV2 + @Trace），编排生成/校验规则(Model) + 持久化。
 * 棋盘用一维 81 格数组（copy-on-write 整体赋值）；题面固定格 fixed 为私有。
 * 本游戏无暂停玩法：status 只有 进行中 ⇄ 已结束 两态。
 */
import { GameDifficulty, GameStatus } from '../common/GameConstants';
import { ContinuationValidation as V } from '../common/GameSessionTransfer';
import { GameDataManager } from '../model/GameData';
import { GameSoundEvent, gameSound } from '../common/GameSound';
import { GameLifecycleObserver } from '../common/GameLifecycleBus';
import { PuzzleResult, SudokuRules } from '../model/game/SudokuModel';
import { RandomSource, RealRandom, SeededRandom } from '../model/game/RandomSource';
import {
  canSafelyContinueDaily,
  DAILY_CONTINUATION_UNSUPPORTED,
  DailyChallengeContinuation,
  DailyChallengeSpec,
  parseDailyContinuation,
  serializeDailyContinuation
} from '../common/DailyChallenge';
import { taskpool } from '@kit.ArkTS';
import { generateSudokuPuzzle } from '../model/game/SudokuTask';

const GAME_ID = 'sudoku';
const MAX_SUDOKU_UNDO = 60;

class SudokuSnapshot {
  board: number[];
  notes: number[];
  constructor(board: number[], notes: number[]) {
    this.board = board;
    this.notes = notes;
  }
}

interface SudokuContinuationState {
  version: number;
  board: number[];
  fixed: boolean[];
  puzzle: number[];
  previousKey: string;
  selectedRow: number;
  selectedCol: number;
  status: GameStatus;
  difficulty: GameDifficulty;
  notes?: number[];
  noteMode?: boolean;
  dailyChallenge?: DailyChallengeContinuation;
}

@ObservedV2
export class SudokuViewModel implements GameLifecycleObserver {
  @Trace board: number[] = [];
  @Trace notes: number[] = [];
  @Trace noteMode: boolean = false;
  @Trace canUndo: boolean = false;
  @Trace selectedRow: number = -1;
  @Trace selectedCol: number = -1;
  @Trace status: GameStatus = GameStatus.PLAYING;
  @Trace difficulty: GameDifficulty = GameDataManager.getInitialDifficulty(GAME_ID);
  /** 退出确认弹窗显隐（F2：对局中返回需确认，防误丢填题进度） */
  @Trace confirmExit: boolean = false;
  @Trace isGenerating: boolean = false;
  @Trace generationFailed: boolean = false;
  @Trace resumePending: boolean = false;
  @Trace saveRestoreFailed: boolean = false;
  @Trace logicRating: number = 0;
  @Trace dailyChallengeDate: string = '';
  @Trace dailyTargetScore: number = 0;
  @Trace dailyChallengeCompleted: boolean = false;
  private savedGameRevision: number = GameDataManager.getSavedGameRevision();
  private dailyChallengeSpec: DailyChallengeSpec | null = null;
  private generation: number = 0;
  private generationTask: taskpool.Task | null = null;
  private undoStack: SudokuSnapshot[] = [];
  private cachedSolution: number[] = [];

  private rules: SudokuRules = new SudokuRules();
  private rng: RandomSource;
  // 题面固定格（Given），整局不变
  private fixed: boolean[] = [];
  // 当前题面（用于「重新开始」还原）
  private puzzle: number[] = [];
  // 题面所属难度与正在请求的新难度可能不同，重开时不能混用。
  private puzzleDifficulty: GameDifficulty = this.difficulty;
  // 上一把题面指纹
  private previousKey: string = '';

  constructor(rng?: RandomSource) {
    this.rng = rng ?? new RealRandom();
  }

  newGame(): void {
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    if (spec !== null) {
      this.startDailyChallenge(spec);
      return;
    }
    gameSound.stop(GAME_ID);
    this.dailyChallengeSpec = null;
    this.dailyChallengeDate = '';
    this.dailyTargetScore = 0;
    this.dailyChallengeCompleted = false;
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    this.cancelGeneration();
    this.isGenerating = false;
    this.generationFailed = false;
    const result: PuzzleResult = this.rules.generatePuzzle(this.difficulty, this.previousKey, this.rng);
    this.previousKey = result.key;
    this.startGame(result.puzzle);
  }

  startDailyChallenge(spec: DailyChallengeSpec): void {
    gameSound.stop(GAME_ID);
    this.dailyChallengeSpec = spec;
    this.dailyChallengeDate = spec.dateKey;
    this.dailyTargetScore = spec.targetScore;
    this.dailyChallengeCompleted = GameDataManager.isDailyChallengeCompleted(spec.dateKey);
    this.difficulty = spec.difficulty;
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    this.cancelGeneration();
    this.isGenerating = false;
    this.generationFailed = false;
    const result: PuzzleResult = this.rules.generatePuzzle(spec.difficulty, '', new SeededRandom(spec.seed));
    this.previousKey = result.key;
    this.startGame(result.puzzle);
  }

  async startDailyChallengeAsync(spec: DailyChallengeSpec): Promise<void> {
    this.dailyChallengeSpec = spec;
    this.dailyChallengeDate = spec.dateKey;
    this.dailyTargetScore = spec.targetScore;
    this.dailyChallengeCompleted = GameDataManager.isDailyChallengeCompleted(spec.dateKey);
    this.difficulty = spec.difficulty;
    this.resumePending = false;
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    this.cancelGeneration();
    const generation: number = this.generation;
    this.isGenerating = true;
    this.generationFailed = false;
    this.status = GameStatus.PLAYING;
    this.selectedRow = -1;
    this.selectedCol = -1;
    try {
      const task: taskpool.Task = new taskpool.Task(generateSudokuPuzzle, spec.difficulty, '', spec.seed);
      this.generationTask = task;
      const puzzle: number[] = await taskpool.execute(task) as number[];
      if (generation !== this.generation) { return; }
      if (puzzle.length !== 81) { throw new Error('Invalid puzzle'); }
      this.previousKey = puzzle.join('');
      this.startGame(puzzle);
    } catch (e) {
      if (generation === this.generation) { this.generationFailed = true; }
    } finally {
      if (generation === this.generation) {
        this.generationTask = null;
        this.isGenerating = false;
      }
    }
  }

  /** UI 入口：后台线程出题，令快速切难度、重开和退出后的旧结果失效。 */
  async newGameAsync(): Promise<void> {
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    if (spec !== null) {
      return this.startDailyChallengeAsync(spec);
    }
    this.dailyChallengeSpec = null;
    this.dailyChallengeDate = '';
    this.dailyTargetScore = 0;
    this.dailyChallengeCompleted = false;
    this.resumePending = false;
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    this.cancelGeneration();
    const generation: number = this.generation;
    this.isGenerating = true;
    this.generationFailed = false;
    this.status = GameStatus.PLAYING;
    this.selectedRow = -1;
    this.selectedCol = -1;
    try {
      const task: taskpool.Task = new taskpool.Task(generateSudokuPuzzle, this.difficulty,
        this.previousKey, Math.floor(this.rng.next() * 2147483647));
      this.generationTask = task;
      const puzzle: number[] = await taskpool.execute(task) as number[];
      if (generation !== this.generation) { return; }
      if (puzzle.length !== 81) { throw new Error('Invalid puzzle'); }
      this.previousKey = puzzle.join('');
      this.startGame(puzzle);
    } catch (e) {
      if (generation === this.generation) { this.generationFailed = true; }
    } finally {
      if (generation === this.generation) {
        this.generationTask = null;
        this.isGenerating = false;
        this.saveCurrentGame();
      }
    }
  }

  private cancelGeneration(): void {
    this.generation++;
    const task: taskpool.Task | null = this.generationTask;
    this.generationTask = null;
    if (task !== null) {
      try { taskpool.cancel(task); } catch (e) { /* 已完成的任务无需取消，代次校验仍有效。 */ }
    }
  }

  restartGame(): void {
    gameSound.stop(GAME_ID);
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    if (spec !== null) {
      if (this.puzzle.length === 81 && this.puzzleDifficulty === spec.difficulty) {
        this.cancelGeneration();
        this.isGenerating = false;
        this.generationFailed = false;
        this.difficulty = spec.difficulty;
        this.startGame(this.puzzle);
        return;
      }
      this.startDailyChallengeAsync(spec);
      return;
    }
    if (this.puzzle.length !== 81 || this.puzzleDifficulty !== this.difficulty) {
      this.newGameAsync(); return;
    }
    this.cancelGeneration();
    this.isGenerating = false;
    this.generationFailed = false;
    this.startGame(this.puzzle);
  }

  private startGame(puzzle: number[]): void {
    this.logicRating = this.rules.logicRating(puzzle);
    this.resumePending = false;
    this.confirmExit = false;
    GameDataManager.recordGameStarted(GAME_ID);
    const b = this.rules.copyGrid(puzzle);
    const f: boolean[] = [];
    for (let i = 0; i < 81; i++) { f.push(puzzle[i] !== 0); }
    this.board = b;
    this.notes = this.rules.emptyGrid();
    this.noteMode = false;
    this.undoStack = [];
    this.canUndo = false;
    this.cachedSolution = [];
    this.fixed = f;
    this.puzzle = this.rules.copyGrid(puzzle);
    this.puzzleDifficulty = this.difficulty;
    this.status = GameStatus.PLAYING;
    this.selectedRow = -1;
    this.selectedCol = -1;
    this.saveCurrentGame();
  }

  changeDifficulty(d: GameDifficulty): void {
    if (this.resumePending || this.dailyChallengeSpec !== null || this.dailyChallengeDate.length > 0) { return; }
    GameDataManager.rememberGameDifficulty(GAME_ID, d);
    if (this.difficulty === d) { return; }
    this.difficulty = d;
    this.newGameAsync();
  }

  selectCell(r: number, c: number): void {
    if (this.isGenerating || this.generationFailed || this.confirmExit || this.resumePending) { return; }
    if (!V.integer(r, 0, 8) || !V.integer(c, 0, 8)) { return; }
    this.selectedRow = r;
    this.selectedCol = c;
  }

  private setCell(index: number, value: number): void {
    const next = this.board.slice();
    next[index] = value;
    this.board = next;
  }

  private pushUndo(): void {
    if (this.board.length !== 81) { return; }
    const notesCopy: number[] = this.notes.length === 81 ? this.notes.slice() : this.rules.emptyGrid();
    this.undoStack.push(new SudokuSnapshot(this.board.slice(), notesCopy));
    if (this.undoStack.length > MAX_SUDOKU_UNDO) { this.undoStack.shift(); }
    this.canUndo = this.undoStack.length > 0;
  }

  private prunePeerNotes(source: number[], idx: number, digit: number): number[] {
    const next: number[] = source.length === 81 ? source.slice() : this.rules.emptyGrid();
    const clearBit: number = ~(1 << (digit - 1));
    const r: number = Math.floor(idx / 9);
    const c: number = idx % 9;
    const br: number = Math.floor(r / 3) * 3;
    const bc: number = Math.floor(c / 3) * 3;
    next[idx] = 0;
    for (let i = 0; i < 9; i++) {
      next[r * 9 + i] = next[r * 9 + i] & clearBit;
      next[i * 9 + c] = next[i * 9 + c] & clearBit;
    }
    for (let rr = br; rr < br + 3; rr++) {
      for (let cc = bc; cc < bc + 3; cc++) {
        next[rr * 9 + cc] = next[rr * 9 + cc] & clearBit;
      }
    }
    return next;
  }

  private isInputBlocked(): boolean {
    return this.isGenerating || this.generationFailed || this.confirmExit || this.resumePending || this.status === GameStatus.OVER;
  }

  toggleNoteMode(): void {
    if (this.isInputBlocked()) { return; }
    this.noteMode = !this.noteMode;
    this.saveCurrentGame();
  }

  hasNote(r: number, c: number, digit: number): boolean {
    const mask: number = this.notes[r * 9 + c] ?? 0;
    return (mask & (1 << (digit - 1))) !== 0;
  }

  setNumber(n: number): void {
    if (this.isInputBlocked() || !V.integer(n, 1, 9)) { return; }
    const r = this.selectedRow;
    const c = this.selectedCol;
    if (r < 0 || c < 0) { return; }
    const idx = r * 9 + c;
    if (this.fixed[idx]) { return; }
    if (this.noteMode) {
      if (this.board[idx] !== 0) { return; }
      this.pushUndo();
      const nextNotes: number[] = this.notes.length === 81 ? this.notes.slice() : this.rules.emptyGrid();
      nextNotes[idx] = nextNotes[idx] ^ (1 << (n - 1));
      this.notes = nextNotes;
      gameSound.play(GAME_ID);
      this.saveRestoreFailed = false;
      this.saveCurrentGame();
      return;
    }
    if (this.board[idx] === n) { return; }
    this.pushUndo();
    this.setCell(idx, n);
    this.notes = this.prunePeerNotes(this.notes, idx, n);
    gameSound.play(GAME_ID);
    this.saveRestoreFailed = false;
    this.checkComplete();
    this.saveCurrentGame();
  }

  erase(): void {
    if (this.isInputBlocked()) { return; }
    const r = this.selectedRow;
    const c = this.selectedCol;
    if (r < 0 || c < 0) { return; }
    const idx = r * 9 + c;
    if (this.fixed[idx]) { return; }
    const hasNoteValue: boolean = (this.notes[idx] ?? 0) !== 0;
    if (this.board[idx] === 0 && !hasNoteValue) { return; }
    this.pushUndo();
    this.setCell(idx, 0);
    if (hasNoteValue) {
      const nextNotes: number[] = this.notes.slice();
      nextNotes[idx] = 0;
      this.notes = nextNotes;
    }
    gameSound.play(GAME_ID);
    this.saveCurrentGame();
  }

  undo(): boolean {
    if (this.isInputBlocked() || this.undoStack.length === 0) { return false; }
    const previous: SudokuSnapshot | undefined = this.undoStack.pop();
    if (!previous) { return false; }
    this.board = previous.board;
    this.notes = previous.notes;
    this.canUndo = this.undoStack.length > 0;
    gameSound.play(GAME_ID);
    this.saveCurrentGame();
    return true;
  }

  useHint(): boolean {
    if (this.isInputBlocked() || this.puzzle.length !== 81) { return false; }
    if (this.cachedSolution.length !== 81) {
      this.cachedSolution = this.rules.solveUnique(this.puzzle);
    }
    if (this.cachedSolution.length !== 81) { return false; }
    let target: number = -1;
    if (this.selectedRow >= 0 && this.selectedCol >= 0) {
      const selected: number = this.selectedRow * 9 + this.selectedCol;
      if (!this.fixed[selected] && this.board[selected] !== this.cachedSolution[selected]) {
        target = selected;
      }
    }
    if (target < 0) {
      for (let i = 0; i < 81; i++) {
        if (!this.fixed[i] && this.board[i] !== this.cachedSolution[i]) {
          target = i;
          break;
        }
      }
    }
    if (target < 0) { return false; }
    const digit: number = this.cachedSolution[target];
    this.selectedRow = Math.floor(target / 9);
    this.selectedCol = target % 9;
    this.pushUndo();
    this.setCell(target, digit);
    this.notes = this.prunePeerNotes(this.notes, target, digit);
    gameSound.play(GAME_ID, GameSoundEvent.REWARD);
    this.saveRestoreFailed = false;
    this.checkComplete();
    this.saveCurrentGame();
    return true;
  }

  @Computed get liveConflicts(): boolean[] {
    return this.board.length === 81 ? this.rules.liveConflicts(this.board) : [];
  }

  @Computed get fullBoardConflicts(): boolean[] {
    if (this.board.length !== 81 || this.board.includes(0)) { return []; }
    return this.board.map((value: number, index: number): boolean =>
      !this.rules.isValidAt(this.board, Math.floor(index / 9), index % 9, value));
  }

  private checkComplete(): void {
    const conflicts: boolean[] = this.fullBoardConflicts;
    if (conflicts.length === 0 || conflicts.includes(true)) { return; }
    gameSound.play(GAME_ID, GameSoundEvent.WIN);
    this.status = GameStatus.OVER;
    // 难度越高完成得分越高
    let score = 100;
    if (this.difficulty === GameDifficulty.NORMAL) { score = 200; }
    else if (this.difficulty === GameDifficulty.HARD) { score = 300; }
    GameDataManager.updateHighScore(GAME_ID, score);
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    if (spec !== null && this.dailyChallengeDate === spec.dateKey &&
      this.difficulty === spec.difficulty && this.puzzleDifficulty === spec.difficulty &&
      !this.dailyChallengeCompleted) {
      this.dailyChallengeCompleted = true;
      GameDataManager.recordDailyChallengeCompleted(spec.dateKey, score);
      GameDataManager.flushNow();
    }
  }

  // —— 供 View 渲染的只读查询 ——
  cellValue(r: number, c: number): number { return this.board[r * 9 + c] ?? 0; }
  isFixed(r: number, c: number): boolean { return this.fixed[r * 9 + c] ?? false; }

  // —— GameLifecycleObserver（完成才计分、无定时器：切后台无需暂停/结算）——
  onAppHidden(): void {
    gameSound.stop(GAME_ID);
    this.saveCurrentGame();
    GameDataManager.flushNow();
  }

  onAppShown(): void {
  }

  /** 系统侧滑返回转发（NavDestination.onBackPressed）。进行中弹确认并拦截 */
  onBackRequested(): boolean {
    return this.requestBack();
  }

  /** 页面返回按钮与系统侧滑共用：进行中弹确认，其余放行。 */
  requestBack(): boolean {
    if (this.resumePending) { return false; }
    if (!GameDataManager.getSetting('confirmExitEnabled', true)) { return false; }
    if (this.status === GameStatus.PLAYING) {
      gameSound.stop(GAME_ID); this.confirmExit = true;
      return true;
    }
    return false;
  }

  dismissExitConfirm(): void {
    this.confirmExit = false;
  }

  /** 页面销毁：取消后台生成任务，并令可能晚到的结果失效。 */
  dispose(): void {
    this.saveCurrentGame();
    GameDataManager.flushNow();
    this.cancelGeneration();
    this.isGenerating = false;
  }

  isPlayTimeActive(): boolean { return this.status === GameStatus.PLAYING && !this.confirmExit && !this.resumePending && !this.isGenerating && !this.generationFailed; }

  offerSavedGame(): boolean {
    const payload: string = GameDataManager.getSavedGame(GAME_ID);
    if (payload.length === 0) { return false; }
    try {
      if (payload.length > 8192) { throw new Error('Oversized saved game'); }
      const state: SudokuContinuationState = JSON.parse(payload) as SudokuContinuationState;
      if (state === null || state.status !== GameStatus.PLAYING || !V.numbers(state.puzzle, 81, 0, 9) ||
          state.puzzle.filter((value: number) => value > 0).length < 17 ||
          !V.numbers(state.board, 81, 0, 9) || this.rules.isComplete(state.board) || !this.importContinuation(payload, false)) {
        throw new Error('Invalid saved game');
      }
      this.resumePending = true;
      return true;
    } catch (e) {
      this.saveRestoreFailed = true;
      GameDataManager.setSavedGame(GAME_ID, '');
      return false;
    }
  }

  continueSavedGame(): void {
    if (!this.resumePending) { return; }
    this.resumePending = false;
  }

  saveCurrentGame(): void {
    if (this.dailyChallengeSpec !== null || this.dailyChallengeDate.length > 0) { return; }
    if (this.resumePending || this.savedGameRevision !== GameDataManager.getSavedGameRevision()) { return; }
    if (this.status === GameStatus.OVER) { GameDataManager.setSavedGame(GAME_ID, ''); return; }
    if (this.isGenerating || this.generationFailed || this.board.length !== 81 || this.puzzleDifficulty !== this.difficulty) { return; }
    GameDataManager.setSavedGame(GAME_ID, this.exportContinuation());
  }

  willSaveOnExit(): boolean {
    return this.dailyChallengeSpec === null && this.dailyChallengeDate.length === 0 &&
      !this.resumePending && this.savedGameRevision === GameDataManager.getSavedGameRevision() &&
      this.status === GameStatus.PLAYING && !this.isGenerating && !this.generationFailed &&
      this.board.length === 81 && this.puzzleDifficulty === this.difficulty;
  }

  hasProgress(): boolean {
    return !this.isGenerating && this.status !== GameStatus.OVER &&
      this.board.some((value: number, index: number) => !this.fixed[index] && (value !== 0 || (this.notes[index] ?? 0) !== 0));
  }

  continuationGameId(): string { return GAME_ID; }

  /** Capture only game data; exporting never pauses or mutates the source game. */
  exportContinuation(): string {
    if (this.isGenerating || this.generationFailed) { throw new Error('Puzzle not ready'); }
    const spec: DailyChallengeSpec | null = this.dailyChallengeSpec;
    const isDaily: boolean = spec !== null || this.dailyChallengeDate.length > 0;
    if (isDaily) {
      if (spec === null || !canSafelyContinueDaily(GAME_ID, spec) ||
        this.difficulty !== spec.difficulty || this.puzzleDifficulty !== spec.difficulty) {
        throw new Error(DAILY_CONTINUATION_UNSUPPORTED);
      }
    }
    const hasNotes: boolean = this.notes.length === 81 && this.notes.some((mask: number) => mask > 0);
    const state: SudokuContinuationState = {
      version: 1,
      board: this.board,
      fixed: this.fixed,
      puzzle: this.puzzle,
      previousKey: this.previousKey,
      selectedRow: this.selectedRow,
      selectedCol: this.selectedCol,
      status: this.status,
      difficulty: this.difficulty,
      notes: hasNotes ? this.notes : undefined,
      noteMode: this.noteMode ? true : undefined,
      dailyChallenge: isDaily ? serializeDailyContinuation(spec) : undefined
    };
    return JSON.stringify(state);
  }

  /** Validate completely before replacing a running game. Rebuild observed class instances. */
  importContinuation(payload: string, allowDaily: boolean = true): boolean {
    try {
      if (payload.length > 65536) { return false; }
      const s: SudokuContinuationState = JSON.parse(payload) as SudokuContinuationState;
      if (s === null || s.version !== 1 || typeof s.previousKey !== 'string' || s.previousKey.length > 4096 ||
          !V.integer(s.selectedRow, -1) ||
          !V.integer(s.selectedCol, -1) ||
          (s.status !== GameStatus.PLAYING && s.status !== GameStatus.PAUSED && s.status !== GameStatus.OVER && s.status !== GameStatus.IDLE) ||
          (s.difficulty !== GameDifficulty.EASY && s.difficulty !== GameDifficulty.NORMAL && s.difficulty !== GameDifficulty.HARD)) { return false; }
      let dailySpec: DailyChallengeSpec | null = null;
      if (s.dailyChallenge !== undefined) {
        if (!allowDaily) { return false; }
        dailySpec = parseDailyContinuation(GAME_ID, s.dailyChallenge, s.difficulty);
        if (dailySpec === null) { return false; }
      }
      if (!V.numbers(s.board, 81, 0, 9) || !V.numbers(s.puzzle, 81, 0, 9) || !V.booleans(s.fixed, 81) ||
          !V.integer(s.selectedRow, -1, 8) || !V.integer(s.selectedCol, -1, 8)) { return false; }
      if (s.notes !== undefined && !V.numbers(s.notes, 81, 0, 511)) { return false; }
      if (s.noteMode !== undefined && typeof s.noteMode !== 'boolean') { return false; }
      for (let i = 0; i < 81; i++) {
        if (s.fixed[i] !== (s.puzzle[i] !== 0) || (s.fixed[i] && s.board[i] !== s.puzzle[i])) { return false; }
      }
      this.cancelGeneration();
      this.board = s.board;
      this.notes = s.notes !== undefined ? s.notes : this.rules.emptyGrid();
      this.noteMode = s.noteMode === true;
      this.undoStack = [];
      this.canUndo = false;
      this.cachedSolution = [];
      this.fixed = s.fixed;
      this.puzzle = s.puzzle;
      this.logicRating = this.rules.logicRating(s.puzzle);
      this.previousKey = s.previousKey;
      this.selectedRow = s.selectedRow;
      this.selectedCol = s.selectedCol;
      this.status = s.status;
      this.difficulty = s.difficulty;
      this.puzzleDifficulty = s.difficulty;
      if (dailySpec !== null) {
        this.dailyChallengeSpec = dailySpec;
        this.dailyChallengeDate = dailySpec.dateKey;
        this.dailyTargetScore = dailySpec.targetScore;
        this.dailyChallengeCompleted = GameDataManager.isDailyChallengeCompleted(dailySpec.dateKey);
      } else {
        this.dailyChallengeSpec = null;
        this.dailyChallengeDate = '';
        this.dailyTargetScore = 0;
        this.dailyChallengeCompleted = false;
      }
      this.confirmExit = false;
      this.resumePending = false;
      this.savedGameRevision = GameDataManager.getSavedGameRevision();
      this.isGenerating = false;
      this.generationFailed = false;
      return true;
    } catch (e) {
      return false;
    }
  }
}
