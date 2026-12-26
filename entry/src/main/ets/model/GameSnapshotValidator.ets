import { GameDifficulty, GameStatus } from '../common/GameConstants';
import { ContinuationValidation as V } from '../common/GameSessionTransfer';
import { isGameAvailable } from '../common/GameAvailability';
import { modesForGame } from '../common/GameModes';
import {
  DailyChallengeContinuation,
  DailyChallengeSpec,
  parseDailyContinuation
} from '../common/DailyChallenge';
import { Game2048Rules } from './game/Game2048Model';
import { SudokuRules } from './game/SudokuModel';
import { MinesweeperRules } from './game/MinesweeperModel';
import { Direction, Point, SnakeRules } from './game/SnakeModel';
import { ActivePiece, SHAPES, TetrisRules } from './game/TetrisModel';
import { BrickBreakerRules, BrickLayout, BallState } from './game/BrickBreakerModel';
import { GuessNumberRules } from './game/GuessNumberModel';
import { KlotskiBlock, KlotskiRules } from './game/KlotskiModel';
import { Card, MemoryCardRules } from './game/MemoryCardModel';
import { COLLECTION_IDS, CollectionModel, CollectionState } from './game/CollectionModel';
import { ExpansionModel, PLAYABLE_EXPANSION_IDS } from './game/ExpansionModel';
import { ExpansionState } from './game/ExpansionState';

const MAX_LOCAL_2048_SUDOKU_LENGTH: number = 8192;
const MAX_LOCAL_COLLECTION_LENGTH: number = 16384;
const MAX_LOCAL_GENERAL_LENGTH: number = 20000;
const MATCH3_MAX_MOVES: number = 30;
const SNAKE_COLS: number = 20;
const SNAKE_ROWS: number = 20;
const TETRIS_COLS: number = 10;
const TETRIS_ROWS: number = 20;
const KLOTSKI_BW: number = 4;
const KLOTSKI_BH: number = 5;

export class MinesweeperValidationResult {
  valid: boolean;
  rows: number;
  cols: number;
  mineCount: number;
  dailySpec: DailyChallengeSpec | null;

  constructor(valid: boolean, rows: number, cols: number, mineCount: number, dailySpec: DailyChallengeSpec | null) {
    this.valid = valid;
    this.rows = rows;
    this.cols = cols;
    this.mineCount = mineCount;
    this.dailySpec = dailySpec;
  }
}

export function legacyMinesweeperMineCount(d: GameDifficulty): number {
  if (d === GameDifficulty.EASY) { return 8; }
  if (d === GameDifficulty.HARD) { return 14; }
  return 10;
}

export function defaultMinesweeperMineCount(d: GameDifficulty): number {
  if (d === GameDifficulty.EASY) { return 10; }
  if (d === GameDifficulty.HARD) { return 45; }
  return 24;
}

export function minesweeperBoardSize(d: GameDifficulty): number {
  if (d === GameDifficulty.EASY) { return 9; }
  if (d === GameDifficulty.HARD) { return 16; }
  return 12;
}

function isPlainObject(value: Object | null | undefined): boolean {
  return value !== null && value !== undefined && typeof value === 'object' && !Array.isArray(value);
}

function isValidStatus(status: GameStatus): boolean {
  return status === GameStatus.PLAYING || status === GameStatus.PAUSED ||
    status === GameStatus.OVER || status === GameStatus.IDLE;
}

function isValidDifficulty(difficulty: GameDifficulty): boolean {
  return difficulty === GameDifficulty.EASY || difficulty === GameDifficulty.NORMAL ||
    difficulty === GameDifficulty.HARD;
}

interface Game2048RawState {
  version: number;
  board: number[][];
  score: number;
  highScore: number;
  status: GameStatus;
  difficulty: GameDifficulty;
  reached2048?: boolean;
  dailyChallenge?: DailyChallengeContinuation;
}

interface SudokuRawState {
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

interface MinesweeperRawState {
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

interface Match3RawState {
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

interface SnakeRawState {
  version: number;
  snake: Point[];
  food: Point;
  score: number;
  highScore: number;
  status: GameStatus;
  difficulty: GameDifficulty;
  direction: Direction;
  pendingTurn: Direction | null;
  started: boolean;
}

interface TetrisRawState {
  version: number;
  board: number[][];
  piece: ActivePiece | null;
  nextIndex?: number;
  holdIndex?: number;
  holdUsed?: boolean;
  bag?: number[];
  score: number;
  highScore: number;
  level: number;
  status: GameStatus;
  difficulty: GameDifficulty;
}

interface WhackMoleRawState {
  version: number;
  rulesVersion?: number;
  holes: boolean[];
  score: number;
  highScore: number;
  timeLeft: number;
  status: GameStatus;
  difficulty: GameDifficulty;
  countdownRemainingMs: number;
}

interface BrickBreakerRawState {
  version: number;
  score: number;
  highScore: number;
  lives: number;
  level: number;
  status: GameStatus;
  ball: BallState;
  layouts: BrickLayout[];
  bricksAlive: boolean[];
  paddleCenterX: number;
  started: boolean;
  levelClearMsg: boolean;
}

interface SlidePuzzleRawState {
  version: number;
  board: number[];
  steps: number;
  best: number;
  difficultyBest?: number;
  unclassifiedScore?: number;
  status: GameStatus;
  difficulty: GameDifficulty;
}

interface KlotskiRawState {
  version: number;
  blocks: KlotskiBlock[];
  selId: string;
  stepCount: number;
  status: GameStatus;
  difficulty: GameDifficulty;
}

interface GuessRecordRaw {
  guess: string;
  a: number;
  b: number;
  seq: number;
}

interface GuessNumberRawState {
  version: number;
  secret: string;
  input: string;
  records: GuessRecordRaw[];
  isWin: boolean;
  status: GameStatus;
  tries: number;
  difficulty: GameDifficulty;
  recordSeq: number;
}

interface MemoryCardRawState {
  version: number;
  cards: Card[];
  flippedIdxs: number[];
  matchedCount: number;
  attempts: number;
  bestScore: number;
  difficultyBest?: number;
  unclassifiedScore?: number;
  status: GameStatus;
  difficulty: GameDifficulty;
  locked: boolean;
  pendingMatch: boolean;
}

interface CollectionRawSnapshot {
  version: number;
  state: CollectionState;
  recorded: boolean;
}

interface ExpansionRawSnapshot {
  version: number;
  state: ExpansionState;
  recorded: boolean;
  paused: boolean;
  dailyChallenge?: DailyChallengeContinuation;
}

export function validateMinesweeperPayload(
  payload: string,
  allowDaily: boolean,
  requireResumable: boolean,
  maxLength: number
): MinesweeperValidationResult {
  const invalid: MinesweeperValidationResult = new MinesweeperValidationResult(false, 0, 0, 0, null);
  try {
    if (typeof payload !== 'string' || payload.length === 0 || payload.length > maxLength) { return invalid; }
    const s: MinesweeperRawState = JSON.parse(payload) as MinesweeperRawState;
    if (!isPlainObject(s) || s.version !== 1 || !isValidStatus(s.status) ||
      !V.integer(s.flagCount) || !isValidDifficulty(s.difficulty) || !V.integer(s.elapsed) ||
      typeof s.gameResult !== 'boolean' || typeof s.timerRunning !== 'boolean' ||
      typeof s.minesPlaced !== 'boolean') {
      return invalid;
    }
    if (requireResumable && s.status === GameStatus.OVER) { return invalid; }

    let dailySpec: DailyChallengeSpec | null = null;
    if (s.dailyChallenge !== undefined) {
      if (!allowDaily) { return invalid; }
      dailySpec = parseDailyContinuation('minesweeper', s.dailyChallenge, s.difficulty);
      if (dailySpec === null) { return invalid; }
    }

    let legacyNoSize: boolean = false;
    let rows: number = 9;
    let cols: number = 9;
    if (s.rows === undefined && s.cols === undefined) {
      legacyNoSize = true;
    } else {
      if (!V.integer(s.rows ?? -1, 9, 16) || !V.integer(s.cols ?? -1, 9, 16)) { return invalid; }
      rows = s.rows as number;
      cols = s.cols as number;
      if (!((rows === 9 && cols === 9) || (rows === 12 && cols === 12) || (rows === 16 && cols === 16))) {
        return invalid;
      }
    }

    if (s.difficulty === GameDifficulty.EASY && rows !== 9) { return invalid; }
    if (s.difficulty === GameDifficulty.NORMAL && rows !== 12 && rows !== 9) { return invalid; }
    if (s.difficulty === GameDifficulty.HARD && rows !== 16 && rows !== 9) { return invalid; }
    if (dailySpec !== null) {
      const expectedSize: number = minesweeperBoardSize(dailySpec.difficulty);
      if (rows !== expectedSize || cols !== expectedSize) { return invalid; }
    }

    const nextRules: MinesweeperRules = new MinesweeperRules(rows, cols);
    if (!V.matrix(s.board, rows, cols, -1, 8) || !V.boolMatrix(s.revealed, rows, cols) ||
      !V.boolMatrix(s.flagged, rows, cols) || s.flagCount !== nextRules.countFlags(s.flagged)) {
      return invalid;
    }

    let boardMines: number = 0;
    for (let r: number = 0; r < rows; r++) {
      for (let c: number = 0; c < cols; c++) {
        if (s.board[r][c] === -1) { boardMines++; }
      }
    }

    let allowedMines: number[] = [];
    if (dailySpec !== null) {
      allowedMines = [defaultMinesweeperMineCount(dailySpec.difficulty)];
    } else if (rows === 12) {
      allowedMines = [24];
    } else if (rows === 16) {
      allowedMines = [45];
    } else if (s.difficulty === GameDifficulty.EASY) {
      allowedMines = [8, 10];
    } else if (s.difficulty === GameDifficulty.NORMAL) {
      allowedMines = [10];
    } else {
      allowedMines = [14];
    }

    let resolvedMineCount: number = 0;
    if (s.mineCount !== undefined) {
      if (!V.integer(s.mineCount, 1, rows * cols - 9) || !allowedMines.includes(s.mineCount)) {
        return invalid;
      }
      resolvedMineCount = s.mineCount;
    } else if (s.minesPlaced) {
      if (!allowedMines.includes(boardMines)) { return invalid; }
      resolvedMineCount = boardMines;
    } else if (legacyNoSize) {
      resolvedMineCount = legacyMinesweeperMineCount(s.difficulty);
    } else if (rows === 9) {
      resolvedMineCount = s.difficulty === GameDifficulty.HARD ? 14 : 10;
    } else {
      resolvedMineCount = defaultMinesweeperMineCount(s.difficulty);
    }

    if (s.minesPlaced) {
      if (boardMines !== resolvedMineCount) { return invalid; }
    } else {
      if (boardMines !== 0) { return invalid; }
    }

    return new MinesweeperValidationResult(true, rows, cols, resolvedMineCount, dailySpec);
  } catch (e) {
    return invalid;
  }
}

function isValid2048(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_2048_SUDOKU_LENGTH) { return false; }
    const s: Game2048RawState = JSON.parse(payload) as Game2048RawState;
    if (!isPlainObject(s) || s.version !== 1 || s.dailyChallenge !== undefined ||
      !V.integer(s.score) || !V.integer(s.highScore) || s.status !== GameStatus.PLAYING ||
      !isValidDifficulty(s.difficulty)) {
      return false;
    }
    if (s.reached2048 !== undefined && typeof s.reached2048 !== 'boolean') { return false; }
    if (!V.matrix(s.board, 4, 4, 0, 1073741824)) { return false; }
    let tileCount: number = 0;
    for (let r: number = 0; r < 4; r++) {
      for (let c: number = 0; c < 4; c++) {
        const value: number = s.board[r][c];
        if (value !== 0) {
          if (value < 2 || !Number.isInteger(Math.log2(value))) { return false; }
          tileCount++;
        }
      }
    }
    if (tileCount < 2) { return false; }
    return !new Game2048Rules(4).isGameOver(s.board);
  } catch (e) {
    return false;
  }
}

function isValidSudoku(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_2048_SUDOKU_LENGTH) { return false; }
    const s: SudokuRawState = JSON.parse(payload) as SudokuRawState;
    if (!isPlainObject(s) || s.version !== 1 || s.dailyChallenge !== undefined ||
      typeof s.previousKey !== 'string' || s.previousKey.length > 4096 ||
      !V.integer(s.selectedRow, -1, 8) || !V.integer(s.selectedCol, -1, 8) ||
      s.status !== GameStatus.PLAYING || !isValidDifficulty(s.difficulty)) {
      return false;
    }
    if (!V.numbers(s.board, 81, 0, 9) || !V.numbers(s.puzzle, 81, 0, 9) || !V.booleans(s.fixed, 81)) {
      return false;
    }
    if (s.notes !== undefined && !V.numbers(s.notes, 81, 0, 511)) { return false; }
    if (s.noteMode !== undefined && typeof s.noteMode !== 'boolean') { return false; }
    let givens: number = 0;
    for (let i: number = 0; i < 81; i++) {
      if (s.puzzle[i] > 0) { givens++; }
      if (s.fixed[i] !== (s.puzzle[i] !== 0) || (s.fixed[i] && s.board[i] !== s.puzzle[i])) {
        return false;
      }
    }
    if (givens < 17) { return false; }
    return !new SudokuRules().isComplete(s.board);
  } catch (e) {
    return false;
  }
}

function isValidMatch3(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: Match3RawState = JSON.parse(payload) as Match3RawState;
    if (!isPlainObject(s) || s.version !== 1 || s.dailyChallenge !== undefined ||
      !V.integer(s.score) || !V.integer(s.highScore) || !V.integer(s.movesLeft, 0, MATCH3_MAX_MOVES) ||
      !isValidStatus(s.status) || s.status === GameStatus.OVER ||
      !V.integer(s.selectedRow, -1, 7) || !V.integer(s.selectedCol, -1, 7) ||
      (s.selectedRow === -1) !== (s.selectedCol === -1)) {
      return false;
    }
    if (!V.matrix(s.board, 8, 8, 0, 5)) { return false; }
    if (s.specials !== undefined && !V.matrix(s.specials, 8, 8, 0, 4)) { return false; }
    return true;
  } catch (e) {
    return false;
  }
}

function isValidSnake(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: SnakeRawState = JSON.parse(payload) as SnakeRawState;
    if (!isPlainObject(s) || s.version !== 1 || !V.integer(s.score) || !V.integer(s.highScore) ||
      !isValidStatus(s.status) || s.status === GameStatus.OVER || !isValidDifficulty(s.difficulty) ||
      typeof s.started !== 'boolean') {
      return false;
    }
    if (!Array.isArray(s.snake) || s.snake.length < 1 || s.snake.length > SNAKE_COLS * SNAKE_ROWS ||
      !V.integer(s.direction, 0, 3) || (s.pendingTurn !== null && !V.integer(s.pendingTurn, 0, 3))) {
      return false;
    }
    const occupied: Set<number> = new Set<number>();
    for (let i: number = 0; i < s.snake.length; i++) {
      const p: Point = s.snake[i];
      if (!isPlainObject(p) || !V.integer(p.x, 0, SNAKE_COLS - 1) || !V.integer(p.y, 0, SNAKE_ROWS - 1)) {
        return false;
      }
      if (i > 0) {
        const previous: Point = s.snake[i - 1];
        if (Math.abs(previous.x - p.x) + Math.abs(previous.y - p.y) !== 1) { return false; }
      }
      occupied.add(p.y * SNAKE_COLS + p.x);
    }
    if (occupied.size !== s.snake.length || !isPlainObject(s.food) ||
      !V.integer(s.food.x, 0, SNAKE_COLS - 1) || !V.integer(s.food.y, 0, SNAKE_ROWS - 1) ||
      occupied.has(s.food.y * SNAKE_COLS + s.food.x)) {
      return false;
    }
    const rules: SnakeRules = new SnakeRules(SNAKE_COLS, SNAKE_ROWS);
    if (s.pendingTurn !== null && !rules.turnAllowed(s.direction, s.pendingTurn)) { return false; }
    return true;
  } catch (e) {
    return false;
  }
}

function isValidTetris(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: TetrisRawState = JSON.parse(payload) as TetrisRawState;
    if (!isPlainObject(s) || s.version !== 1 || !V.integer(s.score) || !V.integer(s.highScore) ||
      !V.integer(s.level, 1) || !isValidStatus(s.status) || s.status === GameStatus.OVER ||
      !isValidDifficulty(s.difficulty)) {
      return false;
    }
    if (!V.matrix(s.board, TETRIS_ROWS, TETRIS_COLS, 0, 7)) { return false; }
    if (s.nextIndex !== undefined && !V.integer(s.nextIndex, 0, SHAPES.length - 1)) { return false; }
    if (s.holdIndex !== undefined && !V.integer(s.holdIndex, 0, SHAPES.length - 1)) { return false; }
    if (s.holdUsed !== undefined && typeof s.holdUsed !== 'boolean') { return false; }
    if (s.bag !== undefined && (!Array.isArray(s.bag) || s.bag.length > SHAPES.length ||
      !V.numbers(s.bag, s.bag.length, 0, SHAPES.length - 1))) {
      return false;
    }
    const rules: TetrisRules = new TetrisRules(TETRIS_COLS, TETRIS_ROWS);
    const p: ActivePiece | null = s.piece;
    if (p !== null) {
      if (!isPlainObject(p) || !V.integer(p.idx, 0, 6) ||
        !V.integer(p.rot, 0, rules.rotationCount(p.idx) - 1) ||
        !V.integer(p.x, -4, TETRIS_COLS) || !V.integer(p.y, -4, TETRIS_ROWS)) {
        return false;
      }
    } else if (s.status !== GameStatus.IDLE) {
      return false;
    }
    return true;
  } catch (e) {
    return false;
  }
}

function isValidWhackMole(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: WhackMoleRawState = JSON.parse(payload) as WhackMoleRawState;
    if (!isPlainObject(s) || s.version !== 1) { return false; }
    const rulesVersion: number = s.rulesVersion ?? 1;
    if (!V.integer(s.score) || !V.integer(s.highScore) || !V.integer(s.timeLeft, 1) ||
      !isValidStatus(s.status) || s.status === GameStatus.OVER || !isValidDifficulty(s.difficulty) ||
      !V.integer(s.countdownRemainingMs, 1, 1000) || !V.integer(rulesVersion, 1, 2) ||
      !V.booleans(s.holes, 9)) {
      return false;
    }
    const limit: number = rulesVersion === 1
      ? (s.difficulty === GameDifficulty.EASY ? 40 : s.difficulty === GameDifficulty.HARD ? 20 : 30)
      : 30;
    return s.timeLeft <= limit;
  } catch (e) {
    return false;
  }
}

function isValidBrickBreaker(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: BrickBreakerRawState = JSON.parse(payload) as BrickBreakerRawState;
    if (!isPlainObject(s) || s.version !== 1 || !V.integer(s.score) || !V.integer(s.highScore) ||
      !V.integer(s.lives, 0, 3) || !V.integer(s.level, 1) ||
      !isValidStatus(s.status) || s.status === GameStatus.OVER ||
      !V.finite(s.paddleCenterX) || typeof s.started !== 'boolean' || typeof s.levelClearMsg !== 'boolean') {
      return false;
    }
    if (!Array.isArray(s.layouts) || s.layouts.length < 1 || s.layouts.length > 100 ||
      !V.booleans(s.bricksAlive, s.layouts.length) || !isPlainObject(s.ball) ||
      !V.finite(s.ball.x) || !V.finite(s.ball.y) || !V.finite(s.ball.vx) || !V.finite(s.ball.vy) ||
      s.ball.radius !== BrickBreakerRules.BALL_RADIUS) {
      return false;
    }
    for (let i: number = 0; i < s.layouts.length; i++) {
      const b: BrickLayout = s.layouts[i];
      if (!isPlainObject(b) || !V.integer(b.row, 0, 20) || !V.integer(b.col, 0, 20) || !V.integer(b.scoreValue)) {
        return false;
      }
    }
    return true;
  } catch (e) {
    return false;
  }
}

function isValidSlidePuzzle(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: SlidePuzzleRawState = JSON.parse(payload) as SlidePuzzleRawState;
    if (!isPlainObject(s) || s.version !== 1 || !V.integer(s.steps) ||
      (s.difficultyBest !== undefined && !V.integer(s.difficultyBest)) ||
      (s.unclassifiedScore !== undefined && !V.integer(s.unclassifiedScore)) ||
      ((s.difficultyBest === undefined) !== (s.unclassifiedScore === undefined)) ||
      !V.integer(s.best) || !isValidStatus(s.status) || s.status === GameStatus.OVER ||
      !isValidDifficulty(s.difficulty)) {
      return false;
    }
    const size: number = s.difficulty === GameDifficulty.EASY ? 3 : (s.difficulty === GameDifficulty.HARD ? 5 : 4);
    return V.numbers(s.board, size * size, 0, size * size - 1) && new Set<number>(s.board).size === size * size;
  } catch (e) {
    return false;
  }
}

function isValidKlotski(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: KlotskiRawState = JSON.parse(payload) as KlotskiRawState;
    if (!isPlainObject(s) || s.version !== 1 || typeof s.selId !== 'string' || s.selId.length > 4096 ||
      !V.integer(s.stepCount) || !isValidStatus(s.status) || s.status === GameStatus.OVER ||
      !isValidDifficulty(s.difficulty)) {
      return false;
    }
    const rules: KlotskiRules = new KlotskiRules(KLOTSKI_BW, KLOTSKI_BH);
    const layout: KlotskiBlock[] = rules.layout(s.difficulty);
    if (!Array.isArray(s.blocks) || s.blocks.length !== layout.length) { return false; }
    const occupied: Set<number> = new Set<number>();
    const ids: Set<string> = new Set<string>();
    for (let i: number = 0; i < s.blocks.length; i++) {
      const b: KlotskiBlock = s.blocks[i];
      if (!isPlainObject(b) || typeof b.id !== 'string' || !V.integer(b.w, 1, 2) || !V.integer(b.h, 1, 2) ||
        !V.integer(b.x, 0, KLOTSKI_BW - b.w) || !V.integer(b.y, 0, KLOTSKI_BH - b.h) ||
        typeof b.target !== 'boolean') {
        return false;
      }
      const original: KlotskiBlock | undefined = rules.find(layout, b.id);
      if (original === undefined || original.w !== b.w || original.h !== b.h || original.target !== b.target) {
        return false;
      }
      ids.add(b.id);
      for (let y: number = b.y; y < b.y + b.h; y++) {
        for (let x: number = b.x; x < b.x + b.w; x++) {
          const cell: number = y * KLOTSKI_BW + x;
          if (occupied.has(cell)) { return false; }
          occupied.add(cell);
        }
      }
    }
    return ids.size === layout.length && (s.selId === '' || ids.has(s.selId));
  } catch (e) {
    return false;
  }
}

function isValidGuessNumber(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: GuessNumberRawState = JSON.parse(payload) as GuessNumberRawState;
    if (!isPlainObject(s) || s.version !== 1 || typeof s.secret !== 'string' || s.secret.length > 4096 ||
      typeof s.input !== 'string' || s.input.length > 4096 || typeof s.isWin !== 'boolean' ||
      !isValidStatus(s.status) || s.status === GameStatus.OVER || !V.integer(s.tries) ||
      !isValidDifficulty(s.difficulty) || !V.integer(s.recordSeq)) {
      return false;
    }
    const rules: GuessNumberRules = new GuessNumberRules();
    const length: number = rules.secretLength(s.difficulty);
    if (!/^[0-9]+$/.test(s.secret) || s.secret.length !== length || new Set<string>(s.secret.split('')).size !== length ||
      s.input.length > length || (s.input.length > 0 && !/^[0-9]+$/.test(s.input)) ||
      !Array.isArray(s.records) || s.records.length !== s.tries || s.tries > rules.maxTries(s.difficulty)) {
      return false;
    }
    for (let i: number = 0; i < s.records.length; i++) {
      const r: GuessRecordRaw = s.records[i];
      if (!isPlainObject(r) || typeof r.guess !== 'string' || r.guess.length !== length ||
        !V.integer(r.a, 0, length) || !V.integer(r.b, 0, length) || !V.integer(r.seq, 1)) {
        return false;
      }
    }
    return true;
  } catch (e) {
    return false;
  }
}

function isValidMemoryCard(payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const s: MemoryCardRawState = JSON.parse(payload) as MemoryCardRawState;
    if (!isPlainObject(s) || s.version !== 1 || !V.integer(s.matchedCount) ||
      (s.difficultyBest !== undefined && !V.integer(s.difficultyBest)) ||
      (s.unclassifiedScore !== undefined && !V.integer(s.unclassifiedScore)) ||
      ((s.difficultyBest === undefined) !== (s.unclassifiedScore === undefined)) ||
      !V.integer(s.attempts) || !V.integer(s.bestScore) ||
      !isValidStatus(s.status) || s.status === GameStatus.OVER || !isValidDifficulty(s.difficulty) ||
      typeof s.locked !== 'boolean' || typeof s.pendingMatch !== 'boolean') {
      return false;
    }
    const rules: MemoryCardRules = new MemoryCardRules();
    const pairs: number = rules.pairCount(s.difficulty);
    if (!Array.isArray(s.cards) || s.cards.length !== pairs * 2 || s.matchedCount > pairs ||
      !Array.isArray(s.flippedIdxs) || s.flippedIdxs.length > 2 ||
      !V.numbers(s.flippedIdxs, s.flippedIdxs.length, 0, s.cards.length - 1)) {
      return false;
    }
    for (let i: number = 0; i < s.cards.length; i++) {
      const c: Card = s.cards[i];
      if (!isPlainObject(c) || !V.integer(c.id) || typeof c.emoji !== 'string' || c.emoji.length > 32 ||
        typeof c.flipped !== 'boolean' || typeof c.matched !== 'boolean') {
        return false;
      }
    }
    return s.locked === (s.flippedIdxs.length === 2);
  } catch (e) {
    return false;
  }
}

function isValidCollection(gameId: string, payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_COLLECTION_LENGTH) { return false; }
    const snapshot: CollectionRawSnapshot = JSON.parse(payload) as CollectionRawSnapshot;
    if (!isPlainObject(snapshot) || snapshot.version !== 1 || typeof snapshot.recorded !== 'boolean') {
      return false;
    }
    const s: CollectionState = snapshot.state;
    if (!isPlainObject(s)) { return false; }
    const elapsedMs: number = s.elapsedMs ?? 0;
    const goalPost: number = s.goalPost ?? 2;
    const minimumMoves: number = s.minimumMoves ?? 0;
    const markEmpty: boolean = s.markEmpty ?? false;
    const variant: number = s.variant ?? 0;
    if (!modesForGame(gameId).includes(s.id) || !COLLECTION_IDS.includes(s.id) || !V.integer(s.level, 0, 2) ||
      !V.integer(s.cols, 1, 11) || !V.integer(s.selected, -1, 120) || !V.integer(s.player, 1, 2) ||
      !V.integer(s.moves, 0, 1000000) || !V.integer(s.round, 0, 10) || !V.integer(s.score, 0, 100000) ||
      !V.integer(s.answer, -1000, 1000000) || !V.integer(s.cursor, 0, 121) || !V.integer(s.phase, 0, 2) ||
      s.outcome !== 0 || typeof s.prompt !== 'string' || s.prompt.length > 200 ||
      !Number.isFinite(s.signalAt) || s.signalAt < 0 || !V.integer(elapsedMs, 0, 1000000000) ||
      !V.integer(goalPost, 0, 2) || !V.integer(minimumMoves, 0, 1000) || typeof markEmpty !== 'boolean' ||
      !V.integer(variant, 0, 1) ||
      !Array.isArray(s.board) || s.board.length > 121 || !V.numbers(s.board, s.board.length, -1, 1000) ||
      !Array.isArray(s.target) || s.target.length > 36 || !V.numbers(s.target, s.target.length, 0, 1000) ||
      !Array.isArray(s.choices) || s.choices.length > 6 || !V.numbers(s.choices, s.choices.length, -1000, 1000)) {
      return false;
    }
    const expected: CollectionModel = new CollectionModel();
    expected.start(s.id, s.level);
    if (s.cols !== expected.state.cols || s.board.length !== expected.state.board.length ||
      s.target.length !== expected.state.target.length || s.choices.length !== expected.state.choices.length) {
      return false;
    }
    if (['hanoi', 'flood', 'compare'].includes(s.id) &&
      s.choices.some((value: number, index: number) => value !== expected.state.choices[index])) {
      return false;
    }
    if (s.id === 'hanoi' && (!V.numbers(s.board, s.board.length, 0, 2) || !V.integer(s.selected, -1, 2))) {
      return false;
    }
    if (s.id === 'peg') {
      if (s.selected >= s.board.length || (s.selected >= 0 && s.board[s.selected] !== 1)) { return false; }
      for (let i: number = 0; i < s.board.length; i++) {
        const r: number = Math.floor(i / 5);
        const c: number = i % 5;
        const valid: boolean = variant === 1 ? (r >= 1 && r <= 3) || (c >= 1 && c <= 3) : r === 2 || c === 2;
        if (valid ? !V.integer(s.board[i], 0, 1) : s.board[i] !== -1) { return false; }
      }
    }
    if (s.id === 'maze' && (!V.numbers(s.board, s.board.length, 0, 1) || s.cursor >= s.board.length ||
      s.answer !== s.board.length - s.cols - 2 || s.board[s.cursor] !== 0 || s.board[s.answer] !== 0)) {
      return false;
    }
    if (s.id === 'lights' && !V.numbers(s.board, s.board.length, 0, 1)) { return false; }
    if (s.id === 'nonogram' && (!V.numbers(s.board, s.board.length, 0, 2) || !V.numbers(s.target, s.target.length, 0, 1))) {
      return false;
    }
    if (s.id === 'flood' && (!V.numbers(s.board, s.board.length, 0, 3) || !V.integer(s.answer, 1, s.board.length + 4))) {
      return false;
    }
    if (s.id === 'memorysequence' && (!V.numbers(s.target, s.target.length, 1, 9) || s.cursor > s.target.length ||
      s.board.some((value: number, index: number) => value !== index + 1))) {
      return false;
    }
    if (s.id === 'schulte' && (new Set<number>(s.board).size !== s.board.length ||
      !V.numbers(s.board, s.board.length, 1, s.board.length) || !V.integer(s.answer, 1, s.board.length + 1))) {
      return false;
    }
    if (expected.isQuiz() && (!s.choices.includes(s.answer) || new Set<number>(s.choices).size !== s.choices.length)) {
      return false;
    }
    return true;
  } catch (e) {
    return false;
  }
}

function isValidExpansion(gameId: string, payload: string): boolean {
  try {
    if (payload.length === 0 || payload.length > MAX_LOCAL_GENERAL_LENGTH) { return false; }
    const snapshot: ExpansionRawSnapshot = JSON.parse(payload) as ExpansionRawSnapshot;
    if (!isPlainObject(snapshot) || snapshot.version !== 1 || snapshot.dailyChallenge !== undefined ||
      typeof snapshot.recorded !== 'boolean' || typeof snapshot.paused !== 'boolean') {
      return false;
    }
    const state: ExpansionState = snapshot.state;
    if (!isPlainObject(state) || !modesForGame(gameId).includes(state.id) || state.outcome !== 0) {
      return false;
    }
    const expected: ExpansionModel = new ExpansionModel();
    expected.start(state.id, 1);
    return expected.valid(state);
  } catch (e) {
    return false;
  }
}

export class GameSnapshotValidator {
  /** Pure, side-effect-free validation for local saved game snapshots embedded in backups. */
  static isValidSavedGame(gameId: string, payload: string): boolean {
    if (typeof gameId !== 'string' || typeof payload !== 'string' || payload.length === 0) { return false; }
    if (gameId === 'reaction' || !isGameAvailable(gameId)) { return false; }
    if (gameId === '2048') { return isValid2048(payload); }
    if (gameId === 'sudoku') { return isValidSudoku(payload); }
    if (gameId === 'minesweeper') { return validateMinesweeperPayload(payload, false, true, MAX_LOCAL_GENERAL_LENGTH).valid; }
    if (gameId === 'match3') { return isValidMatch3(payload); }
    if (gameId === 'snake') { return isValidSnake(payload); }
    if (gameId === 'tetris') { return isValidTetris(payload); }
    if (gameId === 'whackmole') { return isValidWhackMole(payload); }
    if (gameId === 'brickbreaker') { return isValidBrickBreaker(payload); }
    if (gameId === 'slidepuzzle') { return isValidSlidePuzzle(payload); }
    if (gameId === 'klotski') { return isValidKlotski(payload); }
    if (gameId === 'guessnumber') { return isValidGuessNumber(payload); }
    if (gameId === 'memorycard') { return isValidMemoryCard(payload); }
    if (COLLECTION_IDS.includes(gameId)) { return isValidCollection(gameId, payload); }
    if (PLAYABLE_EXPANSION_IDS.includes(gameId)) { return isValidExpansion(gameId, payload); }
    return false;
  }
}
