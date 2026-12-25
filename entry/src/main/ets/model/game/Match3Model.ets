/**
 * 消消乐（Match3）—— Model 层（纯逻辑，零 ArkUI 依赖）
 *
 * 只负责棋盘规则：生成无三连棋盘、查找连线、消除、重力下落、补位。
 * 随机数通过 RandomSource 接口注入（生产 RealRandom，测试 SeededRandom）。
 */
import { RandomSource } from './RandomSource';

const ROWS = 8;
const COLS = 8;
const GEM_TYPES = 6;

export enum Match3Special {
  NONE = 0,
  ROW = 1,
  COL = 2,
  BOMB = 3,
  RAINBOW = 4
}

export class Match3StepResult {
  board: number[][];
  specials: number[][];
  points: number;
  chainLevel: number;
  removedCount: number;

  constructor(board: number[][], specials: number[][], points: number, chainLevel: number, removedCount: number) {
    this.board = board;
    this.specials = specials;
    this.points = points;
    this.chainLevel = chainLevel;
    this.removedCount = removedCount;
  }
}

export class Match3ChainPlan {
  steps: Match3StepResult[];
  finalBoard: number[][];
  finalSpecials: number[][];
  totalGained: number;
  reshuffled: boolean;

  constructor(steps: Match3StepResult[], finalBoard: number[][], finalSpecials: number[][], totalGained: number, reshuffled: boolean) {
    this.steps = steps;
    this.finalBoard = finalBoard;
    this.finalSpecials = finalSpecials;
    this.totalGained = totalGained;
    this.reshuffled = reshuffled;
  }
}

class MatchRun {
  horizontal: boolean;
  r: number;
  c: number;
  len: number;
  color: number;

  constructor(horizontal: boolean, r: number, c: number, len: number, color: number) {
    this.horizontal = horizontal;
    this.r = r;
    this.c = c;
    this.len = len;
    this.color = color;
  }
}

/** 消除结果：新棋盘 + 被消除数量 */
export class RemoveResult {
  board: number[][];
  removedCount: number;

  constructor(board: number[][], removedCount: number) {
    this.board = board;
    this.removedCount = removedCount;
  }
}

/** 交换结果：新棋盘 + 是否形成连线 */
export class SwapResult {
  board: number[][];
  hasMatch: boolean;

  constructor(board: number[][], hasMatch: boolean) {
    this.board = board;
    this.hasMatch = hasMatch;
  }
}

/** 连锁消除单轮结果 */
export class ChainRoundResult {
  board: number[][];
  removedCount: number;
  chainLevel: number;

  constructor(board: number[][], removedCount: number, chainLevel: number) {
    this.board = board;
    this.removedCount = removedCount;
    this.chainLevel = chainLevel;
  }
}

/** 连锁消除完整结果：最终棋盘 + 总得分增量 + 连锁轮数 */
export class ChainResult {
  board: number[][];
  totalGained: number;
  chainRounds: number;

  constructor(board: number[][], totalGained: number, chainRounds: number) {
    this.board = board;
    this.totalGained = totalGained;
    this.chainRounds = chainRounds;
  }
}

export class Match3Rules {
  getRows(): number { return ROWS; }
  getCols(): number { return COLS; }
  getGemTypes(): number { return GEM_TYPES; }

  /** 生成无现成三连且至少有一步合法交换的 8×8 棋盘 */
  generateBoard(rng: RandomSource): number[][] {
    for (let attempt = 0; attempt < 16; attempt++) {
      const board: number[][] = this.randomBoard(rng);
      if (!this.hasMatches(board) && this.hasLegalSwap(board)) {
        return board;
      }
    }
    // 随机源退化时仍须提供可玩的棋盘。
    return this.fallbackBoard();
  }

  private fallbackBoard(): number[][] {
    const board: number[][] = [];
    for (let r = 0; r < ROWS; r++) {
      const row: number[] = [];
      for (let c = 0; c < COLS; c++) {
        row.push((r + c) % GEM_TYPES);
      }
      board.push(row);
    }
    // 交换 (0,1) 和 (1,1) 后，首行前三格形成三连。
    board[0][2] = 0;
    board[1][1] = 0;
    return board;
  }

  private randomBoard(rng: RandomSource): number[][] {
    const board: number[][] = [];
    const choices: number[] = [];
    for (let r = 0; r < ROWS; r++) {
      const row: number[] = [];
      for (let c = 0; c < COLS; c++) {
        // 生成时排除会形成三连的颜色，避免整盘反复废弃重抽。
        choices.length = 0;
        for (let type = 0; type < GEM_TYPES; type++) {
          if (c >= 2 && row[c - 1] === type && row[c - 2] === type) { continue; }
          if (r >= 2 && board[r - 1][c] === type && board[r - 2][c] === type) { continue; }
          choices.push(type);
        }
        row.push(choices[Math.floor(rng.next() * choices.length)]);
      }
      board.push(row);
    }
    return board;
  }

  /** 棋盘是否存在任何 ≥3 同色横竖连线 */
  hasMatches(board: number[][]): boolean {
    // 横向检查
    for (let r = 0; r < ROWS; r++) {
      for (let c = 0; c < COLS - 2; c++) {
        if (board[r][c] >= 0 && board[r][c] === board[r][c + 1] && board[r][c] === board[r][c + 2]) {
          return true;
        }
      }
    }
    // 纵向检查
    for (let c = 0; c < COLS; c++) {
      for (let r = 0; r < ROWS - 2; r++) {
        if (board[r][c] >= 0 && board[r][c] === board[r + 1][c] && board[r][c] === board[r + 2][c]) {
          return true;
        }
      }
    }
    return false;
  }

  /** 稳定棋盘上是否存在能形成三连的相邻交换 */
  hasLegalSwap(board: number[][]): boolean {
    if (this.hasMatches(board)) { return false; }
    const candidate: number[][] = this.clone(board);
    for (let r = 0; r < ROWS; r++) {
      for (let c = 0; c < COLS; c++) {
        if (c + 1 < COLS && candidate[r][c] !== candidate[r][c + 1]) {
          const current: number = candidate[r][c];
          const other: number = candidate[r][c + 1];
          candidate[r][c] = other;
          candidate[r][c + 1] = current;
          const legal: boolean = this.hasMatchAt(candidate, r, c) || this.hasMatchAt(candidate, r, c + 1);
          candidate[r][c] = current;
          candidate[r][c + 1] = other;
          if (legal) { return true; }
        }
        if (r + 1 < ROWS && candidate[r][c] !== candidate[r + 1][c]) {
          const current: number = candidate[r][c];
          const other: number = candidate[r + 1][c];
          candidate[r][c] = other;
          candidate[r + 1][c] = current;
          const legal: boolean = this.hasMatchAt(candidate, r, c) || this.hasMatchAt(candidate, r + 1, c);
          candidate[r][c] = current;
          candidate[r + 1][c] = other;
          if (legal) { return true; }
        }
      }
    }
    return false;
  }

  /** 交换只可能在两个交换位置形成新连线，无需为每个候选扫描整盘。 */
  private hasMatchAt(board: number[][], row: number, col: number): boolean {
    const type: number = board[row][col];
    if (type < 0) { return false; }
    let count: number = 1;
    for (let c = col - 1; c >= 0 && board[row][c] === type; c--) { count++; }
    for (let c = col + 1; c < COLS && board[row][c] === type; c++) { count++; }
    if (count >= 3) { return true; }
    count = 1;
    for (let r = row - 1; r >= 0 && board[r][col] === type; r--) { count++; }
    for (let r = row + 1; r < ROWS && board[r][col] === type; r++) { count++; }
    return count >= 3;
  }

  /** 查找所有匹配格，返回 boolean[][] 标记 */
  findMatches(board: number[][]): boolean[][] {
    const matched: boolean[][] = [];
    for (let r = 0; r < ROWS; r++) {
      const row: boolean[] = [];
      for (let c = 0; c < COLS; c++) {
        row.push(false);
      }
      matched.push(row);
    }

    // 横向连线
    for (let r = 0; r < ROWS; r++) {
      let c = 0;
      while (c < COLS) {
        if (board[r][c] < 0) { c++; continue; }
        let len = 1;
        while (c + len < COLS && board[r][c + len] === board[r][c] && board[r][c + len] >= 0) {
          len++;
        }
        if (len >= 3) {
          for (let k = 0; k < len; k++) {
            matched[r][c + k] = true;
          }
        }
        c += len;
      }
    }

    // 纵向连线
    for (let c = 0; c < COLS; c++) {
      let r = 0;
      while (r < ROWS) {
        if (board[r][c] < 0) { r++; continue; }
        let len = 1;
        while (r + len < ROWS && board[r + len][c] === board[r][c] && board[r + len][c] >= 0) {
          len++;
        }
        if (len >= 3) {
          for (let k = 0; k < len; k++) {
            matched[r + k][c] = true;
          }
        }
        r += len;
      }
    }

    return matched;
  }

  /** 判断两个格是否相邻（上下左右） */
  isAdjacent(r1: number, c1: number, r2: number, c2: number): boolean {
    const dr = Math.abs(r1 - r2);
    const dc = Math.abs(c1 - c2);
    return (dr === 1 && dc === 0) || (dr === 0 && dc === 1);
  }

  /** 交换两格位置，返回新棋盘 */
  swap(board: number[][], r1: number, c1: number, r2: number, c2: number): number[][] {
    const next = this.clone(board);
    const temp = next[r1][c1];
    next[r1][c1] = next[r2][c2];
    next[r2][c2] = temp;
    return next;
  }

  /** 尝试交换并检查是否形成连线 */
  trySwap(board: number[][], r1: number, c1: number, r2: number, c2: number): SwapResult {
    const swapped = this.swap(board, r1, c1, r2, c2);
    const hasMatch = this.hasMatches(swapped);
    return new SwapResult(swapped, hasMatch);
  }

  /** 消除匹配格（标记为 -1），返回新棋盘和消除数量 */
  removeMatches(board: number[][], matched: boolean[][]): RemoveResult {
    const next = this.clone(board);
    let removedCount = 0;
    for (let r = 0; r < ROWS; r++) {
      for (let c = 0; c < COLS; c++) {
        if (matched[r][c]) {
          next[r][c] = -1;
          removedCount++;
        }
      }
    }
    return new RemoveResult(next, removedCount);
  }

  /** 重力下落 + 顶部随机补位，返回填满的新棋盘 */
  applyGravity(board: number[][], rng: RandomSource): number[][] {
    const next = this.clone(board);
    for (let c = 0; c < COLS; c++) {
      // 将非空宝石向下压实
      let writeRow = ROWS - 1;
      for (let r = ROWS - 1; r >= 0; r--) {
        if (next[r][c] >= 0) {
          if (writeRow !== r) {
            next[writeRow][c] = next[r][c];
            next[r][c] = -1;
          }
          writeRow--;
        }
      }
      // 顶部空缺补随机新宝石
      for (let r = writeRow; r >= 0; r--) {
        next[r][c] = Math.floor(rng.next() * GEM_TYPES);
      }
    }
    return next;
  }

  emptySpecials(): number[][] {
    const arr: number[][] = [];
    for (let r = 0; r < ROWS; r++) {
      const row: number[] = [];
      for (let c = 0; c < COLS; c++) { row.push(Match3Special.NONE); }
      arr.push(row);
    }
    return arr;
  }

  private emptyBool(): boolean[][] {
    const arr: boolean[][] = [];
    for (let r = 0; r < ROWS; r++) {
      const row: boolean[] = [];
      for (let c = 0; c < COLS; c++) { row.push(false); }
      arr.push(row);
    }
    return arr;
  }

  private maxRunAt(board: number[][], row: number, col: number): number {
    const type: number = board[row][col];
    if (type < 0) { return 0; }
    let hCount: number = 1;
    for (let c = col - 1; c >= 0 && board[row][c] === type; c--) { hCount++; }
    for (let c = col + 1; c < COLS && board[row][c] === type; c++) { hCount++; }
    let vCount: number = 1;
    for (let r = row - 1; r >= 0 && board[r][col] === type; r--) { vCount++; }
    for (let r = row + 1; r < ROWS && board[r][col] === type; r++) { vCount++; }
    return Math.max(hCount, vCount);
  }

  /** 查找一步合法交换，优先返回能合成特殊宝石或包含特殊宝石的移动。 */
  findHintMove(board: number[][], specials?: number[][]): number[] {
    let best: number[] = [];
    let bestScore: number = -1;
    const candidate: number[][] = this.clone(board);
    for (let r = 0; r < ROWS; r++) {
      for (let c = 0; c < COLS; c++) {
        const dirs: number[][] = [[0, 1], [1, 0]];
        for (let di = 0; di < dirs.length; di++) {
          const r2: number = r + dirs[di][0];
          const c2: number = c + dirs[di][1];
          if (r2 >= ROWS || c2 >= COLS) { continue; }
          const s1: number = specials ? specials[r][c] : Match3Special.NONE;
          const s2: number = specials ? specials[r2][c2] : Match3Special.NONE;
          if (s1 === Match3Special.RAINBOW && s2 === Match3Special.RAINBOW) { return [r, c, r2, c2]; }
          if (s1 === Match3Special.RAINBOW || s2 === Match3Special.RAINBOW) {
            if (bestScore < 100) { bestScore = 100; best = [r, c, r2, c2]; }
            continue;
          }
          if (candidate[r][c] === candidate[r2][c2]) { continue; }
          const first: number = candidate[r][c];
          const second: number = candidate[r2][c2];
          candidate[r][c] = second;
          candidate[r2][c2] = first;
          const maxLen: number = Math.max(this.maxRunAt(candidate, r, c), this.maxRunAt(candidate, r2, c2));
          candidate[r][c] = first;
          candidate[r2][c2] = second;
          if (maxLen >= 3) {
            const score: number = maxLen * 10 + (s1 !== Match3Special.NONE || s2 !== Match3Special.NONE ? 5 : 0);
            if (score > bestScore) { bestScore = score; best = [r, c, r2, c2]; }
          }
        }
      }
    }
    return best;
  }

  hasLegalSwapWithSpecials(board: number[][], specials: number[][]): boolean {
    if (this.hasMatches(board)) { return false; }
    return this.findHintMove(board, specials).length === 4;
  }

  private collectRuns(board: number[][]): MatchRun[] {
    const runs: MatchRun[] = [];
    for (let r = 0; r < ROWS; r++) {
      let c = 0;
      while (c < COLS) {
        if (board[r][c] < 0) { c++; continue; }
        let len = 1;
        while (c + len < COLS && board[r][c + len] === board[r][c]) { len++; }
        if (len >= 3) { runs.push(new MatchRun(true, r, c, len, board[r][c])); }
        c += len;
      }
    }
    for (let c = 0; c < COLS; c++) {
      let r = 0;
      while (r < ROWS) {
        if (board[r][c] < 0) { r++; continue; }
        let len = 1;
        while (r + len < ROWS && board[r + len][c] === board[r][c]) { len++; }
        if (len >= 3) { runs.push(new MatchRun(false, r, c, len, board[r][c])); }
        r += len;
      }
    }
    return runs;
  }

  private runContains(run: MatchRun, r: number, c: number): boolean {
    if (run.horizontal) { return r === run.r && c >= run.c && c < run.c + run.len; }
    return c === run.c && r >= run.r && r < run.r + run.len;
  }

  private dominantColor(board: number[][]): number {
    const counts: number[] = new Array<number>(GEM_TYPES).fill(0);
    for (let r = 0; r < ROWS; r++) {
      for (let c = 0; c < COLS; c++) {
        const v: number = board[r][c];
        if (v >= 0 && v < GEM_TYPES) { counts[v]++; }
      }
    }
    let best: number = 0;
    for (let i = 1; i < GEM_TYPES; i++) {
      if (counts[i] > counts[best]) { best = i; }
    }
    return best;
  }

  private applyGravityWithSpecials(board: number[][], specials: number[][], rng: RandomSource): void {
    for (let c = 0; c < COLS; c++) {
      let writeRow = ROWS - 1;
      for (let r = ROWS - 1; r >= 0; r--) {
        if (board[r][c] >= 0) {
          if (writeRow !== r) {
            board[writeRow][c] = board[r][c];
            specials[writeRow][c] = specials[r][c];
            board[r][c] = -1;
            specials[r][c] = Match3Special.NONE;
          }
          writeRow--;
        }
      }
      for (let r = writeRow; r >= 0; r--) {
        board[r][c] = Math.floor(rng.next() * GEM_TYPES);
        specials[r][c] = Match3Special.NONE;
      }
    }
  }

  /** 规划一次交换引发的完整连锁步骤（含特殊宝石合成与引爆）；非法返回 null。 */
  planSwap(board: number[][], specials: number[][], r1: number, c1: number, r2: number, c2: number, rng: RandomSource): Match3ChainPlan | null {
    if (!this.isAdjacent(r1, c1, r2, c2)) { return null; }
    if (r1 < 0 || r1 >= ROWS || c1 < 0 || c1 >= COLS || r2 < 0 || r2 >= ROWS || c2 < 0 || c2 >= COLS) { return null; }
    let curBoard: number[][] = this.swap(board, r1, c1, r2, c2);
    let curSpecials: number[][] = this.clone(specials);
    const spTemp: number = curSpecials[r1][c1];
    curSpecials[r1][c1] = curSpecials[r2][c2];
    curSpecials[r2][c2] = spTemp;

    const s1: number = curSpecials[r1][c1];
    const s2: number = curSpecials[r2][c2];
    const rainbowSwap: boolean = s1 === Match3Special.RAINBOW || s2 === Match3Special.RAINBOW;
    if (!rainbowSwap && !this.hasMatches(curBoard)) { return null; }

    const steps: Match3StepResult[] = [];
    let totalGained: number = 0;
    let round: number = 0;

    while (round < 32) {
      const useRainbowMask: boolean = round === 0 && rainbowSwap;
      if (!useRainbowMask && !this.hasMatches(curBoard)) { break; }
      round++;

      const cleared: boolean[][] = this.emptyBool();
      const spawned: number[][] = this.emptySpecials();
      let initialRainbowTriggered: number = 0;

      if (useRainbowMask) {
        if (s1 === Match3Special.RAINBOW && s2 === Match3Special.RAINBOW) {
          for (let r = 0; r < ROWS; r++) {
            for (let c = 0; c < COLS; c++) { cleared[r][c] = true; }
          }
          curSpecials[r1][c1] = Match3Special.NONE;
          curSpecials[r2][c2] = Match3Special.NONE;
          initialRainbowTriggered = 2;
        } else {
          const targetColor: number = s1 === Match3Special.RAINBOW ? curBoard[r2][c2] : curBoard[r1][c1];
          cleared[r1][c1] = s1 === Match3Special.RAINBOW;
          cleared[r2][c2] = s2 === Match3Special.RAINBOW;
          curSpecials[r1][c1] = s1 === Match3Special.RAINBOW ? Match3Special.NONE : curSpecials[r1][c1];
          curSpecials[r2][c2] = s2 === Match3Special.RAINBOW ? Match3Special.NONE : curSpecials[r2][c2];
          for (let r = 0; r < ROWS; r++) {
            for (let c = 0; c < COLS; c++) {
              if (curBoard[r][c] === targetColor) { cleared[r][c] = true; }
            }
          }
          initialRainbowTriggered = 1;
        }
      } else {
        const runs: MatchRun[] = this.collectRuns(curBoard);
        const hMatch: boolean[][] = this.emptyBool();
        const vMatch: boolean[][] = this.emptyBool();
        for (let i = 0; i < runs.length; i++) {
          const run: MatchRun = runs[i];
          for (let k = 0; k < run.len; k++) {
            const rr: number = run.horizontal ? run.r : run.r + k;
            const cc: number = run.horizontal ? run.c + k : run.c;
            cleared[rr][cc] = true;
            if (run.horizontal) { hMatch[rr][cc] = true; }
            else { vMatch[rr][cc] = true; }
          }
        }
        const bombVisited: boolean[][] = this.emptyBool();
        for (let r = 0; r < ROWS; r++) {
          for (let c = 0; c < COLS; c++) {
            if (!(hMatch[r][c] && vMatch[r][c]) || bombVisited[r][c]) { continue; }
            const color: number = curBoard[r][c];
            spawned[r][c] = Match3Special.BOMB;
            const q: number[] = [r * COLS + c];
            bombVisited[r][c] = true;
            let head = 0;
            while (head < q.length) {
              const cur: number = q[head++];
              const cr: number = Math.floor(cur / COLS);
              const cc: number = cur % COLS;
              const dirs: number[][] = [[-1, 0], [1, 0], [0, -1], [0, 1]];
              for (let di = 0; di < dirs.length; di++) {
                const nr: number = cr + dirs[di][0];
                const nc: number = cc + dirs[di][1];
                if (nr >= 0 && nr < ROWS && nc >= 0 && nc < COLS && !bombVisited[nr][nc] &&
                    curBoard[nr][nc] === color && (hMatch[nr][nc] || vMatch[nr][nc])) {
                  bombVisited[nr][nc] = true;
                  q.push(nr * COLS + nc);
                }
              }
            }
          }
        }
        for (let i = 0; i < runs.length; i++) {
          const run: MatchRun = runs[i];
          if (run.len < 4) { continue; }
          let alreadyHasHigher: boolean = false;
          for (let k = 0; k < run.len; k++) {
            const rr: number = run.horizontal ? run.r : run.r + k;
            const cc: number = run.horizontal ? run.c + k : run.c;
            if (spawned[rr][cc] === Match3Special.BOMB || spawned[rr][cc] === Match3Special.RAINBOW) {
              alreadyHasHigher = true;
            }
          }
          if (alreadyHasHigher && run.len === 4) { continue; }
          let targetR: number = run.horizontal ? run.r : run.r + Math.floor(run.len / 2);
          let targetC: number = run.horizontal ? run.c + Math.floor(run.len / 2) : run.c;
          if (round === 1) {
            if (this.runContains(run, r2, c2)) { targetR = r2; targetC = c2; }
            else if (this.runContains(run, r1, c1)) { targetR = r1; targetC = c1; }
          }
          if (run.len >= 5) {
            spawned[targetR][targetC] = Match3Special.RAINBOW;
          } else if (spawned[targetR][targetC] === Match3Special.NONE) {
            spawned[targetR][targetC] = run.horizontal ? Match3Special.ROW : Match3Special.COL;
          }
        }
      }

      const triggered: boolean[][] = this.emptyBool();
      let triggeredCount: number = initialRainbowTriggered;
      const queue: number[] = [];
      for (let r = 0; r < ROWS; r++) {
        for (let c = 0; c < COLS; c++) {
          if (cleared[r][c] && curSpecials[r][c] !== Match3Special.NONE) {
            triggered[r][c] = true;
            queue.push(r * COLS + c);
          }
        }
      }
      let qHead = 0;
      while (qHead < queue.length) {
        const idx: number = queue[qHead++];
        const tr: number = Math.floor(idx / COLS);
        const tc: number = idx % COLS;
        const kind: number = curSpecials[tr][tc];
        if (kind === Match3Special.NONE) { continue; }
        triggeredCount++;
        const blast: number[] = [];
        if (kind === Match3Special.ROW) {
          for (let c = 0; c < COLS; c++) { blast.push(tr * COLS + c); }
        } else if (kind === Match3Special.COL) {
          for (let r = 0; r < ROWS; r++) { blast.push(r * COLS + tc); }
        } else if (kind === Match3Special.BOMB) {
          for (let dr = -1; dr <= 1; dr++) {
            for (let dc = -1; dc <= 1; dc++) {
              const nr: number = tr + dr;
              const nc: number = tc + dc;
              if (nr >= 0 && nr < ROWS && nc >= 0 && nc < COLS) { blast.push(nr * COLS + nc); }
            }
          }
        } else if (kind === Match3Special.RAINBOW) {
          const targetColor: number = curBoard[tr][tc] >= 0 ? curBoard[tr][tc] : this.dominantColor(curBoard);
          for (let r = 0; r < ROWS; r++) {
            for (let c = 0; c < COLS; c++) {
              if (curBoard[r][c] === targetColor) { blast.push(r * COLS + c); }
            }
          }
        }
        for (let b = 0; b < blast.length; b++) {
          const bi: number = blast[b];
          const br: number = Math.floor(bi / COLS);
          const bc: number = bi % COLS;
          cleared[br][bc] = true;
          if (!triggered[br][bc] && curSpecials[br][bc] !== Match3Special.NONE) {
            triggered[br][bc] = true;
            queue.push(bi);
          }
        }
      }

      let removedCount: number = 0;
      for (let r = 0; r < ROWS; r++) {
        for (let c = 0; c < COLS; c++) {
          if (spawned[r][c] !== Match3Special.NONE) {
            curSpecials[r][c] = spawned[r][c];
            cleared[r][c] = false;
          } else if (cleared[r][c]) {
            curBoard[r][c] = -1;
            curSpecials[r][c] = Match3Special.NONE;
            removedCount++;
          }
        }
      }
      const points: number = removedCount * 10 * round + triggeredCount * 40;
      totalGained += points;
      this.applyGravityWithSpecials(curBoard, curSpecials, rng);
      steps.push(new Match3StepResult(this.clone(curBoard), this.clone(curSpecials), points, round, removedCount));
    }

    let reshuffled: boolean = false;
    if (this.hasMatches(curBoard) || !this.hasLegalSwapWithSpecials(curBoard, curSpecials)) {
      curBoard = this.generateBoard(rng);
      curSpecials = this.emptySpecials();
      reshuffled = true;
    }
    return new Match3ChainPlan(steps, curBoard, curSpecials, totalGained, reshuffled);
  }

  /**
   * 完整连锁消除流程：从当前棋盘出发，反复查找→消除→补位，直到无连线。
   * 计分规则：第 N 轮消除每个宝石 10×N 分。
   * 返回最终棋盘、总得分增量、连锁轮数。
   */
  resolveChain(board: number[][], rng: RandomSource): ChainResult {
    let currentBoard = board;
    let totalGained = 0;
    let chainRounds = 0;

    // 退化随机源也必须有限时间结束，避免同步循环永久阻塞 UI。
    while (chainRounds < 32 && this.hasMatches(currentBoard)) {
      chainRounds++;
      const matched = this.findMatches(currentBoard);
      const removeRes = this.removeMatches(currentBoard, matched);
      const points = removeRes.removedCount * 10 * chainRounds;
      totalGained += points;
      currentBoard = this.applyGravity(removeRes.board, rng);
    }

    // 连锁结束后的死局重新发牌，分数和剩余步数由调用方保留。
    if (this.hasMatches(currentBoard) || !this.hasLegalSwap(currentBoard)) {
      currentBoard = this.generateBoard(rng);
    }
    return new ChainResult(currentBoard, totalGained, chainRounds);
  }

  private clone(board: number[][]): number[][] {
    const arr: number[][] = [];
    for (let i = 0; i < board.length; i++) {
      arr.push(board[i].slice());
    }
    return arr;
  }
}
