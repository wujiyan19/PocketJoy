/**
 * 猜数字 —— ViewModel 层
 *
 * 持有 UI 状态（@ObservedV2 + @Trace），编排规则(Model) + 持久化。
 * View 只与它交互；列表项类型 GuessRecord 也定义在此层，View 从本模块 import。
 */
import { GameDifficulty, GameStatus } from '../common/GameConstants';
import { ContinuationValidation as V } from '../common/GameSessionTransfer';
import { GameDataManager } from '../model/GameData';
import { GameSoundEvent, gameSound } from '../common/GameSound';
import { LocalGameSave } from '../common/LocalGameSave';
import { GameLifecycleObserver } from '../common/GameLifecycleBus';
import { GuessFeedback, GuessNumberRules } from '../model/game/GuessNumberModel';
import { RandomSource, RealRandom } from '../model/game/RandomSource';

const GAME_ID = 'guessnumber';

/** 一条猜测记录（供 View 列表渲染） */
export class GuessRecord {
  guess: string;
  a: number;
  b: number;
  seq: number;

  constructor(guess: string, a: number, b: number, seq: number) {
    this.guess = guess;
    this.a = a;
    this.b = b;
    this.seq = seq;
  }
}


interface GuessNumberContinuationState {
  version: number;
  secret: string;
  input: string;
  records: GuessRecord[];
  isWin: boolean;
  status: GameStatus;
  tries: number;
  difficulty: GameDifficulty;
  recordSeq: number;
}

@ObservedV2
export class GuessNumberViewModel implements GameLifecycleObserver {
  @Trace secret: string = '';
  @Trace input: string = '';
  @Trace records: GuessRecord[] = [];
  @Trace isWin: boolean = false;
  /** 对局是否仍在进行。胜负由 isWin 表达——那是「结果」，与「状态」是两回事 */
  @Trace status: GameStatus = GameStatus.PLAYING;
  @Trace tries: number = 0;
  @Trace difficulty: GameDifficulty = GameDataManager.getInitialDifficulty(GAME_ID);
  /** 退出确认弹窗显隐（F2：对局中返回需确认，防误丢尝试进度） */
  @Trace confirmExit: boolean = false;
  @Trace resumePending: boolean = false;
  private savedGameRevision: number = GameDataManager.getSavedGameRevision();

  private rules: GuessNumberRules = new GuessNumberRules();
  private rng: RandomSource;
  private recordSeq: number = 0;

  constructor(rng?: RandomSource) {
    this.rng = rng ?? new RealRandom();
  }

  getSecretLength(): number { return this.rules.secretLength(this.difficulty); }
  getMaxTries(): number { return this.rules.maxTries(this.difficulty); }
  getScore(): number { return this.rules.score(this.difficulty, this.tries); }
  isInputComplete(): boolean { return this.input.length === this.getSecretLength(); }

  startGame(): void {
    gameSound.stop(GAME_ID);
    this.confirmExit = false;
    this.resumePending = false;
    this.savedGameRevision = GameDataManager.getSavedGameRevision();
    LocalGameSave.clear(GAME_ID, this.savedGameRevision);
    GameDataManager.recordGameStarted(GAME_ID);
    this.secret = this.rules.generateSecret(this.getSecretLength(), this.rng);
    this.input = '';
    this.records = [];
    this.isWin = false;
    this.status = GameStatus.PLAYING;
    this.tries = 0;
    this.recordSeq = 0;
  }

  changeDifficulty(d: GameDifficulty): void {
    GameDataManager.rememberGameDifficulty(GAME_ID, d);
    if (this.difficulty === d) { return; }
    this.difficulty = d;
    this.startGame();
  }

  pushDigit(d: string): void {
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending || this.isWin ||
        this.input.length >= this.getSecretLength()) { return; }
    if (this.input.indexOf(d) >= 0) { return; }
    this.input += d;
    gameSound.play(GAME_ID);
  }

  deleteDigit(): void {
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending) { return; }
    this.input = this.input.substring(0, this.input.length - 1);
  }

  submit(): void {
    if (this.status !== GameStatus.PLAYING || this.confirmExit || this.resumePending ||
        this.input.length !== this.getSecretLength() || this.isWin) { return; }
    this.tries++;
    const feedback: GuessFeedback = this.rules.evaluate(this.secret, this.input);
    this.recordSeq++;
    const rec = new GuessRecord(this.input, feedback.a, feedback.b, this.recordSeq);
    const newRecs: GuessRecord[] = [rec];
    for (let i = 0; i < this.records.length; i++) { newRecs.push(this.records[i]); }
    this.records = newRecs;
    if (feedback.a === this.getSecretLength()) {
      this.isWin = true;
      this.status = GameStatus.OVER;
      GameDataManager.updateHighScore(GAME_ID, this.getScore());
    }
    if (this.tries >= this.getMaxTries()) { this.status = GameStatus.OVER; }
    if (this.status === GameStatus.OVER) { LocalGameSave.clear(GAME_ID, this.savedGameRevision); }
    gameSound.play(GAME_ID, this.isWin ? GameSoundEvent.WIN : this.status === GameStatus.OVER ? GameSoundEvent.LOSE :
      feedback.a > 0 || feedback.b > 0 ? GameSoundEvent.REWARD : GameSoundEvent.ERROR);
    this.input = '';
  }

  // —— GameLifecycleObserver（完成才计分、无定时器：切后台无需暂停/结算）——
  onAppHidden(): void {
    gameSound.stop(GAME_ID);
    LocalGameSave.persist(GAME_ID, this.hasProgress(), this.status === GameStatus.OVER,
      this.savedGameRevision, this.resumePending, () => this.exportContinuation(), true);
  }

  onAppShown(): void {
  }

  /** 系统侧滑返回转发（NavDestination.onBackPressed）。进行中弹确认并拦截 */
  onBackRequested(): boolean {
    return this.requestBack();
  }

  /** 页面返回按钮与系统侧滑共用：进行中弹确认（进度无保存机制，防误退），其余放行 */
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

  /** 页面销毁：无定时器可停（保持全部 VM 的 dispose 形态统一） */
  dispose(): void {
    LocalGameSave.persist(GAME_ID, this.hasProgress(), this.status === GameStatus.OVER,
      this.savedGameRevision, this.resumePending, () => this.exportContinuation(), true);
  }

  isPlayTimeActive(): boolean { return this.status === GameStatus.PLAYING && !this.confirmExit && !this.resumePending; }

  offerSavedGame(): boolean {
    const payload: string = GameDataManager.getSavedGame(GAME_ID);
    if (payload.length === 0) { return false; }
    if (!this.importContinuation(payload) || this.status === GameStatus.OVER) {
      LocalGameSave.clear(GAME_ID, GameDataManager.getSavedGameRevision());
      return false;
    }
    this.resumePending = true;
    return true;
  }

  continueSavedGame(): void {
    this.resumePending = false;
  }

  willSaveOnExit(): boolean {
    return !this.resumePending && this.savedGameRevision === GameDataManager.getSavedGameRevision() &&
      this.status !== GameStatus.OVER && this.hasProgress() && LocalGameSave.canSaveLocally(GAME_ID);
  }

  hasProgress(): boolean { return this.status !== GameStatus.OVER && (this.tries > 0 || this.input.length > 0); }

  continuationGameId(): string { return GAME_ID; }

  /** Capture only game data; exporting never pauses or mutates the source game. */
  exportContinuation(): string {

    const state: GuessNumberContinuationState = {
      version: 1,
      secret: this.secret,
      input: this.input,
      records: this.records,
      isWin: this.isWin,
      status: this.status,
      tries: this.tries,
      difficulty: this.difficulty,
      recordSeq: this.recordSeq
    };
    return JSON.stringify(state);
  }

  /** Validate completely before replacing a running game. Rebuild observed class instances. */
  importContinuation(payload: string): boolean {
    try {
      if (payload.length > 65536) { return false; }
      const s: GuessNumberContinuationState = JSON.parse(payload) as GuessNumberContinuationState;
      if (s === null || s.version !== 1 || typeof s.secret !== 'string' || s.secret.length > 4096 ||
          typeof s.input !== 'string' || s.input.length > 4096 ||
          typeof s.isWin !== 'boolean' ||
          (s.status !== GameStatus.PLAYING && s.status !== GameStatus.PAUSED && s.status !== GameStatus.OVER && s.status !== GameStatus.IDLE) ||
          !V.integer(s.tries) ||
          (s.difficulty !== GameDifficulty.EASY && s.difficulty !== GameDifficulty.NORMAL && s.difficulty !== GameDifficulty.HARD) ||
          !V.integer(s.recordSeq)) { return false; }
      const length: number = this.rules.secretLength(s.difficulty);
      if (!/^[0-9]+$/.test(s.secret) || s.secret.length !== length || new Set<string>(s.secret.split('')).size !== length ||
          s.input.length > length || (s.input.length > 0 && !/^[0-9]+$/.test(s.input)) ||
          !Array.isArray(s.records) || s.records.length !== s.tries || s.tries > this.rules.maxTries(s.difficulty)) { return false; }
      for (let i = 0; i < s.records.length; i++) {
        const r: GuessRecord = s.records[i];
        if (r === null || typeof r.guess !== 'string' || r.guess.length !== length ||
            !V.integer(r.a, 0, length) || !V.integer(r.b, 0, length) || !V.integer(r.seq, 1)) { return false; }
      }

      this.secret = s.secret;
      this.input = s.input;
      this.records = s.records;
      this.isWin = s.isWin;
      this.status = s.status;
      this.tries = s.tries;
      this.difficulty = s.difficulty;
      this.recordSeq = s.recordSeq;
      this.confirmExit = false;
      this.resumePending = false;
      this.savedGameRevision = GameDataManager.getSavedGameRevision();
      this.records = s.records.map((r: GuessRecord): GuessRecord => new GuessRecord(r.guess, r.a, r.b, r.seq));
      return true;
    } catch (e) {
      return false;
    }
  }
}
