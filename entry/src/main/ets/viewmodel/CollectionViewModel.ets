import { GameDifficulty } from '../common/GameConstants';
import { GameLifecycleBus, GameLifecycleObserver } from '../common/GameLifecycleBus';
import { ContinuationValidation as V } from '../common/GameSessionTransfer';
import { GameDataManager } from '../model/GameData';
import { CollectionModel, CollectionState, COLLECTION_IDS, sameCollectionState, snapshotCollection } from '../model/game/CollectionModel';
import { GameSoundEvent, gameSound } from '../common/GameSound';
import { modesForGame } from '../common/GameModes';
import { LocalGameSave } from '../common/LocalGameSave';
import { systemDateTime } from '@kit.BasicServicesKit';
import { taskpool } from '@kit.ArkTS';
import { generateNonogramTask } from '../model/game/CollectionTask';

interface CollectionSnapshot {
  version: number;
  state: CollectionState;
  recorded: boolean;
}

@ObservedV2
export class CollectionViewModel implements GameLifecycleObserver {
  @Trace state: CollectionState = new CollectionState();
  @Trace difficulty: GameDifficulty = GameDifficulty.NORMAL;
  @Trace confirmExit: boolean = false;
  @Trace resumePending: boolean = false;
  @Trace isFinished: boolean = false;
  @Trace checked: boolean = false;
  @Trace feedback: string = '';
  @Trace lastCorrect: boolean = false;
  @Trace modeId: string = '';
  @Trace modeHighScore: number = 0;
  @Trace isGenerating: boolean = false;
  private model: CollectionModel = new CollectionModel();
  private timer: number = -1;
  private recorded: boolean = false;
  private savedGameRevision: number = GameDataManager.getSavedGameRevision();
  private id: string = '';
  private initialState: CollectionState | null = null;
  private elapsedTimer: number = -1;
  private elapsedStart: number = -1;
  private generation: number = 0;
  private generationTask: taskpool.Task | null = null;

  init(id: string): void {
    this.id = id; this.difficulty = GameDataManager.getInitialDifficulty(id);
    const mode: string = GameDataManager.getTextSetting('mode_' + id, id);
    this.modeId = modesForGame(id).includes(mode) ? mode : id;
  }
  changeMode(mode: string): void {
    if (!modesForGame(this.id).includes(mode) || mode === this.modeId) { return; }
    this.modeId = mode; GameDataManager.setTextSetting('mode_' + this.id, mode); this.startGame();
  }
  private cancelGeneration(): void {
    this.generation++;
    const task: taskpool.Task | null = this.generationTask;
    this.generationTask = null;
    if (task !== null) {
      try { taskpool.cancel(task); } catch (e) { /* already finished */ }
    }
    this.isGenerating = false;
  }

  async startGameAsync(): Promise<void> {
    if (this.modeId !== 'nonogram') {
      this.startGame();
      return;
    }
    GameLifecycleBus.selectSoundMode(this, this.modeId);
    this.cancelGeneration();
    this.disposeTimers(); this.confirmExit = false; this.resumePending = false; this.checked = false; this.recorded = false; this.feedback = '';
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    LocalGameSave.clear(this.id, this.savedGameRevision);
    const generation: number = this.generation;
    const level: number = this.difficulty === GameDifficulty.EASY ? 0 : this.difficulty === GameDifficulty.HARD ? 2 : 1;
    const seed: number = Math.max(1, Math.floor(Math.random() * 2147483646));
    this.isGenerating = true;
    try {
      const task: taskpool.Task = new taskpool.Task(generateNonogramTask, level, seed);
      this.generationTask = task;
      const target: number[] = await taskpool.execute(task) as number[];
      if (generation !== this.generation) { return; }
      const expectedLen: number = (4 + level) * (4 + level);
      if (!Array.isArray(target) || target.length !== expectedLen) {
        throw new Error('Invalid nonogram target');
      }
      this.model.startNonogramWithTarget(level, target);
      GameDataManager.recordGameStarted(this.id);
      this.sync(false);
      this.initialState = this.state;
      this.startElapsed();
    } catch (e) {
      if (generation === this.generation) {
        this.startGame();
      }
    } finally {
      if (generation === this.generation) {
        this.generationTask = null;
        this.isGenerating = false;
      }
    }
  }

  startGame(): void {
    GameLifecycleBus.selectSoundMode(this, this.modeId);
    this.cancelGeneration();
    this.disposeTimers(); this.confirmExit = false; this.resumePending = false; this.checked = false; this.recorded = false; this.feedback = '';
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    LocalGameSave.clear(this.id, this.savedGameRevision);
    const level: number = this.difficulty === GameDifficulty.EASY ? 0 : this.difficulty === GameDifficulty.HARD ? 2 : 1;
    this.model.start(this.modeId, level); GameDataManager.recordGameStarted(this.id); this.sync(false);
    this.initialState = this.state;
    this.startElapsed();
  }
  private startElapsed(): void {
    if (!['schulte', 'hanoi'].includes(this.id) || this.state.outcome !== 0 || this.confirmExit || this.resumePending) { return; }
    if (this.id === 'hanoi' && this.state.selected < 0 && this.state.moves === 0 && this.state.elapsedMs === 0) { return; }
    if (this.id === 'schulte' && this.state.moves === 0 && this.state.elapsedMs === 0) { return; }
    this.elapsedStart = systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, false);
    this.elapsedTimer = setInterval(() => {
      this.checkpointElapsed();
      this.sync(false);
    }, 200);
  }
  private checkpointElapsed(): void {
    if (this.elapsedStart < 0) { return; }
    const now: number = systemDateTime.getUptime(systemDateTime.TimeType.STARTUP, false);
    this.model.state.elapsedMs += Math.max(0, now - this.elapsedStart); this.elapsedStart = now;
  }
  setMarkEmpty(value: boolean): void { this.model.state.markEmpty = value; this.sync(false); }
  changeDifficulty(d: GameDifficulty): void {
    if (d === this.difficulty) { return; }
    this.difficulty = d; GameDataManager.rememberGameDifficulty(this.id, d); this.startGame();
  }
  changeDifficultyAsync(d: GameDifficulty): void {
    if (d === this.difficulty) { return; }
    this.difficulty = d; GameDataManager.rememberGameDifficulty(this.id, d);
    if (this.modeId === 'nonogram') { this.startGameAsync(); } else { this.startGame(); }
  }
  private sync(feedback: boolean = true): void {
    const previous: CollectionState = this.state;
    // Replace the snapshot so ArkUI observes mutations of arrays and scalar model fields.
    this.state = snapshotCollection(this.model.state, previous);
    if (feedback && previous.id === this.modeId && previous.outcome === 0) {
      if (this.state.outcome !== 0) {
        gameSound.play(this.modeId, this.state.outcome === 1 ? GameSoundEvent.WIN : GameSoundEvent.LOSE);
      } else if (this.model.isQuiz() && this.state.round > previous.round) {
        gameSound.play(this.modeId, this.state.score > previous.score ? GameSoundEvent.REWARD : GameSoundEvent.ERROR);
      } else if (this.state.score > previous.score || this.state.phase === 2 && previous.phase === 1 && this.id === 'reaction') {
        gameSound.play(this.modeId, GameSoundEvent.REWARD);
      } else if (this.state.moves !== previous.moves || this.state.selected !== previous.selected ||
        this.state.cursor !== previous.cursor || this.state.phase !== previous.phase) { gameSound.play(this.modeId); }
    }
    this.isFinished = this.state.outcome !== 0;
    const recordLevel: string = this.id === 'reaction' ? 'standard' : this.difficulty;
    this.modeHighScore = GameDataManager.getModeScore(this.modeId, recordLevel);
    if (this.state.outcome !== 0 && !this.recorded) {
      this.recorded = true; this.disposeTimers();
      this.state.elapsedMs = this.model.state.elapsedMs;
      const score: number = this.state.score;
      GameDataManager.updateHighScore(this.id, score);
      const elapsed: number = this.id === 'reaction' ? this.state.answer : this.state.elapsedMs;
      GameDataManager.recordMode(this.modeId, recordLevel, score, this.state.outcome === 1 ? elapsed : 0);
      this.modeHighScore = GameDataManager.getModeScore(this.modeId, recordLevel);
      LocalGameSave.clear(this.id, this.savedGameRevision);
    }
  }
  private scheduleReactionTimer(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
    if (this.id !== 'reaction' || this.state.phase !== 1 || this.state.outcome !== 0 || this.confirmExit) { return; }
    const delay: number = Math.max(1, this.state.signalAt - Date.now());
    this.timer = setTimeout(() => {
      this.timer = -1;
      if (this.id !== 'reaction' || this.model.state.phase !== 1 || this.model.state.outcome !== 0 || this.confirmExit) { return; }
      if (Date.now() < this.model.state.signalAt) {
        this.scheduleReactionTimer();
        return;
      }
      this.model.tick(Date.now());
      this.sync();
    }, delay);
  }
  tap(index: number): void {
    if (this.confirmExit || this.resumePending) { return; }
    if (this.id === 'schulte' && index >= 0 && index < this.state.board.length) {
      this.feedback = this.state.board[index] === this.state.answer ? '' : this.state.board[index].toString();
    }
    this.model.tap(index); this.checked = false; this.sync();
    if (this.id === 'schulte' && this.elapsedTimer < 0) { this.startElapsed(); }
    if (this.id === 'reaction' && this.state.phase === 1 && this.state.outcome === 0 && this.timer < 0) {
      this.scheduleReactionTimer();
    }
  }
  choose(index: number): void {
    if (this.confirmExit || this.resumePending) { return; }
    const answer: number = this.state.answer; const round: number = this.state.round;
    const value: number = this.state.choices[index];
    this.model.choose(index);
    if (this.model.isQuiz() && this.model.state.round > round) {
      this.lastCorrect = value === answer;
      this.feedback = this.modeId === 'compare' ? (answer === -1 ? '＜' : answer === 0 ? '＝' : '＞') : answer.toString();
    }
    this.sync();
    if (this.id === 'hanoi' && this.elapsedTimer < 0) { this.startElapsed(); }
  }
  action(): void {
    if (this.confirmExit || this.resumePending) { return; }
    this.model.action(); this.checked = this.state.id === 'nonogram'; this.sync();
    if (this.checked && this.state.outcome === 0) { gameSound.play(this.modeId, GameSoundEvent.ERROR); }
  }
  move(direction: number): void { this.tap(this.model.neighbor(this.state.cursor, direction)); }
  isQuiz(): boolean { return this.model.isQuiz(); }
  @Computed get reactionBestMs(): number {
    if (this.state.id !== 'reaction') { return -1; }
    let best: number = Number.POSITIVE_INFINITY;
    let score: number = GameDataManager.archivedModeScore('reaction');
    for (const level of ['standard', GameDifficulty.EASY, GameDifficulty.NORMAL, GameDifficulty.HARD]) {
      const time: number = GameDataManager.getModeTime('reaction', level);
      if (time > 0) { best = Math.min(best, time); }
      score = Math.max(score, GameDataManager.getModeScore('reaction', level));
    }
    // Positive scores in older builds encode the exact response time below two seconds.
    if (score > 0 && score <= 2000) { best = Math.min(best, 2000 - score); }
    return Number.isFinite(best) ? best : -1;
  }
  @Computed get floodCells(): number[] { return this.model.floodRegion(this.state.board); }
  legal(index: number): boolean {
    return this.id === 'peg' && this.state.selected >= 0 &&
      [0, 1, 2, 3].some((d: number) => this.model.pegLanding(this.state.selected, d) === index);
  }
  clue(line: number, column: boolean): string { return this.model.clue(this.state.target, line, column); }
  clueSatisfied(line: number, column: boolean): boolean {
    return this.model.clue(this.state.board, line, column) === this.clue(line, column);
  }
  tower(post: number): string {
    const discs: string[] = [];
    for (let i = 0; i < this.state.board.length; i++) { if (this.state.board[i] === post) { discs.push('━'.repeat(i + 1) + ' ' + (i + 1)); } }
    return discs.join('\n');
  }
  onAppHidden(): void {
    gameSound.stop(this.modeId);
    this.disposeTimers();
    if (this.id === 'reaction' && this.state.outcome === 0) { this.model.state.phase = 0; this.model.state.signalAt = 0; this.sync(false); }
    LocalGameSave.persist(this.id, this.hasProgress(), this.state.outcome !== 0, this.savedGameRevision,
      this.resumePending, () => this.exportContinuation(), true);
  }
  onAppShown(): void { if (this.elapsedTimer < 0) { this.startElapsed(); } }
  onBackRequested(): boolean { return this.requestBack(); }
  requestBack(): boolean {
    if (this.resumePending) { return false; }
    if (this.state.outcome !== 0 || !GameDataManager.getSetting('confirmExitEnabled', true)) { return false; }
    this.disposeTimers();
    if (this.id === 'reaction' && this.state.outcome === 0) { this.model.state.phase = 0; this.model.state.signalAt = 0; this.sync(false); }
    gameSound.stop(this.modeId); this.confirmExit = true; return true;
  }
  dismissExitConfirm(): void { this.confirmExit = false; this.onAppShown(); }
  private disposeTimers(): void {
    if (this.timer >= 0) { clearTimeout(this.timer); this.timer = -1; }
    if (this.elapsedTimer >= 0) {
      this.checkpointElapsed(); this.elapsedStart = -1;
      clearInterval(this.elapsedTimer); this.elapsedTimer = -1;
      this.state.elapsedMs = this.model.state.elapsedMs;
    }
  }
  dispose(): void {
    this.cancelGeneration();
    this.disposeTimers();
    LocalGameSave.persist(this.id, this.hasProgress(), this.state.outcome !== 0, this.savedGameRevision,
      this.resumePending, () => this.exportContinuation(), true);
  }
  isPlayTimeActive(): boolean {
    return this.state.id.length > 0 && this.state.outcome === 0 && !this.confirmExit && !this.resumePending;
  }
  offerSavedGame(): boolean {
    if (!LocalGameSave.canSaveLocally(this.id)) { return false; }
    const payload: string = GameDataManager.getSavedGame(this.id);
    if (payload.length === 0) { return false; }
    if (!this.importContinuation(payload) || this.state.outcome !== 0) {
      LocalGameSave.clear(this.id, GameDataManager.getSavedGameRevision());
      return false;
    }
    this.resumePending = true;
    this.disposeTimers();
    return true;
  }
  continueSavedGame(): void {
    if (!this.resumePending) { return; }
    this.resumePending = false;
    this.startElapsed();
  }

  willSaveOnExit(): boolean {
    return !this.resumePending && this.savedGameRevision === GameDataManager.getSavedGameRevision() &&
      this.state.outcome === 0 && this.hasProgress() && LocalGameSave.canSaveLocally(this.id);
  }

  hasProgress(): boolean { return this.state.outcome === 0 && (!this.initialState || !sameCollectionState(this.state, this.initialState)); }

  continuationGameId(): string { return this.id; }
  exportContinuation(): string {
    this.checkpointElapsed();
    const snapshot: CollectionSnapshot = { version: 1, state: this.model.state, recorded: this.recorded };
    return JSON.stringify(snapshot);
  }
  importContinuation(payload: string): boolean {
    try {
      if (payload.length > 16384) { return false; }
      const snapshot: CollectionSnapshot = JSON.parse(payload) as CollectionSnapshot;
      if (snapshot === null || snapshot.version !== 1 || typeof snapshot.recorded !== 'boolean') { return false; }
      const s: CollectionState = snapshot.state;
      if (s !== null) {
        s.elapsedMs = s.elapsedMs ?? 0; s.goalPost = s.goalPost ?? 2;
        s.minimumMoves = s.minimumMoves ?? 0; s.markEmpty = s.markEmpty ?? false;
        s.variant = s.variant ?? 0;
      }
      if (s === null || !modesForGame(this.id).includes(s.id) || !COLLECTION_IDS.includes(s.id) || !V.integer(s.level, 0, 2) ||
        !V.integer(s.cols, 1, 11) || !V.integer(s.selected, -1, 120) || !V.integer(s.player, 1, 2) ||
        !V.integer(s.moves, 0, 1000000) || !V.integer(s.round, 0, 10) || !V.integer(s.score, 0, 100000) ||
        !V.integer(s.answer, -1000, 1000000) || !V.integer(s.cursor, 0, 121) || !V.integer(s.phase, 0, 2) ||
        !V.integer(s.outcome, 0, 3) || typeof s.prompt !== 'string' || s.prompt.length > 200 ||
        !Number.isFinite(s.signalAt) || s.signalAt < 0 || !V.integer(s.elapsedMs, 0, 1000000000) ||
        !V.integer(s.goalPost, 0, 2) || !V.integer(s.minimumMoves, 0, 1000) || typeof s.markEmpty !== 'boolean' || !V.integer(s.variant, 0, 1) ||
        !Array.isArray(s.board) || s.board.length > 121 || !V.numbers(s.board, s.board.length, -1, 1000) ||
        !Array.isArray(s.target) || s.target.length > 36 || !V.numbers(s.target, s.target.length, 0, 1000) ||
        !Array.isArray(s.choices) || s.choices.length > 6 || !V.numbers(s.choices, s.choices.length, -1000, 1000)) { return false; }
      const expected: CollectionModel = new CollectionModel(); expected.start(s.id, s.level);
      if (s.cols !== expected.state.cols || s.board.length !== expected.state.board.length ||
          s.target.length !== expected.state.target.length || s.choices.length !== expected.state.choices.length) { return false; }
      if (['hanoi', 'flood', 'compare'].includes(s.id) &&
          s.choices.some((value: number, index: number) => value !== expected.state.choices[index])) { return false; }
      if (s.id === 'hanoi' && !V.numbers(s.board, s.board.length, 0, 2)) { return false; }
      if (s.id === 'hanoi' && !V.integer(s.selected, -1, 2)) { return false; }
      if (s.id === 'peg') {
        if (s.selected >= s.board.length || (s.selected >= 0 && s.board[s.selected] !== 1)) { return false; }
        for (let i = 0; i < s.board.length; i++) {
          const r: number = Math.floor(i / 5); const c: number = i % 5;
          const valid: boolean = s.variant === 1 ? (r >= 1 && r <= 3) || (c >= 1 && c <= 3) : r === 2 || c === 2;
          if (valid ? !V.integer(s.board[i], 0, 1) : s.board[i] !== -1) { return false; }
        }
      }
      if (s.id === 'maze' && (!V.numbers(s.board, s.board.length, 0, 1) || s.cursor >= s.board.length ||
          s.answer !== s.board.length - s.cols - 2 || s.board[s.cursor] !== 0 || s.board[s.answer] !== 0)) { return false; }
      if (s.id === 'lights' && !V.numbers(s.board, s.board.length, 0, 1)) { return false; }
      if (s.id === 'nonogram' && !V.numbers(s.board, s.board.length, 0, 2)) { return false; }
      if (s.id === 'nonogram' && !V.numbers(s.target, s.target.length, 0, 1)) { return false; }
      if (s.id === 'flood' && (!V.numbers(s.board, s.board.length, 0, 3) || !V.integer(s.answer, 1, s.board.length + 4))) { return false; }
      if (s.id === 'memorysequence' && (!V.numbers(s.target, s.target.length, 1, 9) || s.cursor > s.target.length)) { return false; }
      if (s.id === 'memorysequence' && s.board.some((value: number, index: number) => value !== index + 1)) { return false; }
      if (s.id === 'schulte' && (new Set<number>(s.board).size !== s.board.length ||
          !V.numbers(s.board, s.board.length, 1, s.board.length) || !V.integer(s.answer, 1, s.board.length + 1))) { return false; }
      if (expected.isQuiz() && (!s.choices.includes(s.answer) || new Set<number>(s.choices).size !== s.choices.length)) { return false; }
      this.cancelGeneration(); this.disposeTimers(); this.model.state = s; this.modeId = s.id;
      GameLifecycleBus.selectSoundMode(this, this.modeId);
      this.difficulty = s.level === 0 ? GameDifficulty.EASY : s.level === 2 ? GameDifficulty.HARD : GameDifficulty.NORMAL;
      // A restored result must not award its score a second time.
      this.recorded = snapshot.recorded || s.outcome !== 0;
      if (s.id === 'reaction' && s.outcome === 0) { s.phase = 0; s.signalAt = 0; }
      this.confirmExit = false; this.resumePending = false; this.savedGameRevision = GameDataManager.getSavedGameRevision();
      this.checked = false; this.feedback = ''; this.sync(false); this.startElapsed(); return true;
    } catch (e) { return false; }
  }
}
