import { RandomSource, RealRandom, SeededRandom } from './RandomSource';
import { sameNumbers, snapshotNumbers } from './SnapshotArrays';

function maskClue(mask: number, cols: number): number {
  let packed: number = 0;
  let run: number = 0;
  for (let i: number = 0; i < cols; i++) {
    if (((mask >> i) & 1) === 1) { run++; }
    else if (run > 0) { packed = packed * 8 + run; run = 0; }
  }
  if (run > 0) { packed = packed * 8 + run; }
  return packed;
}

/** Pure bitmask Nonogram line deduction (zero heap allocations inside the inner loop). */
export function isDeducibleNonogram(target: number[], cols: number): boolean {
  if (cols <= 0 || cols > 6 || target.length !== cols * cols) { return false; }
  const fullMask: number = (1 << cols) - 1;
  const rowMasks: number[][] = [];
  const colMasks: number[][] = [];
  for (let r: number = 0; r < cols; r++) {
    let rowBits: number = 0;
    let colBits: number = 0;
    for (let i: number = 0; i < cols; i++) {
      if (target[r * cols + i] === 1) { rowBits |= (1 << i); }
      if (target[i * cols + r] === 1) { colBits |= (1 << i); }
    }
    const rClue: number = maskClue(rowBits, cols);
    const cClue: number = maskClue(colBits, cols);
    const rList: number[] = [];
    const cList: number[] = [];
    for (let mask: number = 0; mask <= fullMask; mask++) {
      if (maskClue(mask, cols) === rClue) { rList.push(mask); }
      if (maskClue(mask, cols) === cClue) { cList.push(mask); }
    }
    rowMasks.push(rList);
    colMasks.push(cList);
  }
  const knownOne: number[] = new Array<number>(cols).fill(0);
  const knownZero: number[] = new Array<number>(cols).fill(0);
  for (let pass: number = 0; pass < cols * cols; pass++) {
    let changed: boolean = false;
    for (let r: number = 0; r < cols; r++) {
      const mustOne: number = knownOne[r];
      const mustZero: number = knownZero[r];
      let allOne: number = fullMask;
      let allZero: number = fullMask;
      let count: number = 0;
      const list: number[] = rowMasks[r];
      for (let i: number = 0; i < list.length; i++) {
        const m: number = list[i];
        if ((m & mustOne) === mustOne && (m & mustZero) === 0) {
          allOne &= m;
          allZero &= (~m) & fullMask;
          count++;
        }
      }
      if (count === 0) { return false; }
      const nextOne: number = mustOne | allOne;
      const nextZero: number = mustZero | allZero;
      if (nextOne !== mustOne || nextZero !== mustZero) {
        knownOne[r] = nextOne;
        knownZero[r] = nextZero;
        changed = true;
      }
    }
    for (let c: number = 0; c < cols; c++) {
      let mustOne: number = 0;
      let mustZero: number = 0;
      const bit: number = 1 << c;
      for (let r: number = 0; r < cols; r++) {
        if ((knownOne[r] & bit) !== 0) { mustOne |= (1 << r); }
        if ((knownZero[r] & bit) !== 0) { mustZero |= (1 << r); }
      }
      let allOne: number = fullMask;
      let allZero: number = fullMask;
      let count: number = 0;
      const list: number[] = colMasks[c];
      for (let i: number = 0; i < list.length; i++) {
        const m: number = list[i];
        if ((m & mustOne) === mustOne && (m & mustZero) === 0) {
          allOne &= m;
          allZero &= (~m) & fullMask;
          count++;
        }
      }
      if (count === 0) { return false; }
      for (let r: number = 0; r < cols; r++) {
        const rBit: number = 1 << r;
        if ((allOne & rBit) !== 0 && (knownOne[r] & bit) === 0) {
          knownOne[r] |= bit;
          changed = true;
        } else if ((allZero & rBit) !== 0 && (knownZero[r] & bit) === 0) {
          knownZero[r] |= bit;
          changed = true;
        }
      }
    }
    let complete: boolean = true;
    for (let r: number = 0; r < cols; r++) {
      if ((knownOne[r] | knownZero[r]) !== fullMask) { complete = false; break; }
    }
    if (complete) { return true; }
    if (!changed) { return false; }
  }
  return false;
}

export function generateNonogramTarget(level: number, seed: number): number[] {
  const cols: number = 4 + level;
  const rng: SeededRandom = new SeededRandom(seed);
  const size: number = cols * cols;
  for (let attempt: number = 0; attempt < 80; attempt++) {
    const target: number[] = new Array<number>(size);
    let hasFilled: boolean = false;
    for (let i: number = 0; i < size; i++) {
      const v: number = Math.floor(rng.next() * 5) < 3 ? 1 : 0;
      target[i] = v;
      if (v === 1) { hasFilled = true; }
    }
    if (hasFilled && isDeducibleNonogram(target, cols)) { return target; }
  }
  const fallback: number[] = new Array<number>(size);
  for (let i: number = 0; i < size; i++) {
    fallback[i] = Math.floor(i / cols) === 0 || i % cols === 0 ? 1 : 0;
  }
  return fallback;
}

/** Original implementations of traditional boards and generated exercises. No external levels/assets. */
export const COLLECTION_IDS: string[] = ['lights', 'flood', 'maze', 'hanoi', 'peg', 'nonogram',
  'arithmetic', 'compare', 'sequence', 'binary', 'targetsum', 'schulte', 'memorysequence', 'reaction'];

export class CollectionState {
  id: string = '';
  level: number = 1;
  cols: number = 3;
  board: number[] = [];
  target: number[] = [];
  choices: number[] = [];
  selected: number = -1;
  player: number = 1;
  moves: number = 0;
  round: number = 0;
  score: number = 0;
  answer: number = 0;
  cursor: number = 0;
  phase: number = 0;
  outcome: number = 0;
  prompt: string = '';
  signalAt: number = 0;
  elapsedMs: number = 0;
  goalPost: number = 2;
  minimumMoves: number = 0;
  markEmpty: boolean = false;
  variant: number = 0;
}

export function snapshotCollection(s: CollectionState, previous: CollectionState): CollectionState {
  return { id: s.id, level: s.level, cols: s.cols, board: snapshotNumbers(s.board, previous.board),
    target: snapshotNumbers(s.target, previous.target), choices: snapshotNumbers(s.choices, previous.choices),
    selected: s.selected, player: s.player, moves: s.moves, round: s.round, score: s.score, answer: s.answer,
    cursor: s.cursor, phase: s.phase, outcome: s.outcome, prompt: s.prompt, signalAt: s.signalAt,
    elapsedMs: s.elapsedMs, goalPost: s.goalPost, minimumMoves: s.minimumMoves, markEmpty: s.markEmpty, variant: s.variant };
}

export function sameCollectionState(a: CollectionState, b: CollectionState): boolean {
  return a === b || (a.moves === b.moves && a.round === b.round && a.elapsedMs === b.elapsedMs &&
    a.selected === b.selected && a.phase === b.phase && a.cursor === b.cursor && a.score === b.score &&
    a.outcome === b.outcome && a.markEmpty === b.markEmpty && a.id === b.id && a.level === b.level &&
    a.cols === b.cols && a.player === b.player && a.answer === b.answer && a.prompt === b.prompt &&
    a.signalAt === b.signalAt && a.goalPost === b.goalPost && a.minimumMoves === b.minimumMoves &&
    a.variant === b.variant && sameNumbers(a.board, b.board) && sameNumbers(a.target, b.target) &&
    sameNumbers(a.choices, b.choices));
}

export class CollectionModel {
  state: CollectionState = new CollectionState();
  private rng: RandomSource;

  constructor(rng: RandomSource = new RealRandom()) { this.rng = rng; }
  private random(n: number): number { return Math.floor(this.rng.next() * n); }
  private shuffle(values: number[]): number[] {
    for (let i = values.length - 1; i > 0; i--) {
      const j: number = this.random(i + 1);
      const tmp: number = values[i]; values[i] = values[j]; values[j] = tmp;
    }
    return values;
  }
  start(id: string, level: number): void {
    this.state = new CollectionState();
    const s: CollectionState = this.state;
    s.id = id; s.level = level;
    if (id === 'lights') {
      s.cols = 3 + level; s.board = new Array<number>(s.cols * s.cols).fill(0);
      for (let i = 0; i < 6 + level * 3; i++) { this.toggle(this.random(s.board.length)); }
      if (s.board.every((v: number) => v === 0)) { this.toggle(0); }
    } else if (id === 'flood') {
      s.cols = 5 + level; s.board = new Array<number>(s.cols * s.cols).fill(0).map(() => this.random(4));
      s.choices = [0, 1, 2, 3];
      if (s.board.every((v: number) => v === s.board[0])) {
        s.board[s.board.length - 1] = (s.board[0] + 1) % 4;
      }
      // Compute an actual winning path; never impose an unverified random-board limit.
      const original: number[] = s.board.slice(); let solution: number = 0;
      while (!s.board.every((v: number) => v === s.board[0])) {
        let best: number[] = s.board; let bestSize: number = -1;
        for (let color = 0; color < 4; color++) {
          if (color === s.board[0]) { continue; }
          const trial: number[] = s.board.slice(); this.fill(trial, color);
          const size: number = this.floodRegion(trial).length;
          if (size > bestSize) { best = trial; bestSize = size; }
        }
        s.board = best; solution++;
      }
      s.board = original; s.answer = solution + 4 - level;
    } else if (id === 'maze') {
      s.cols = 7 + level * 2; this.makeMaze();
    } else if (id === 'hanoi') {
      s.board = new Array<number>(3 + level).fill(0); s.choices = [0, 1, 2];
      s.goalPost = this.random(2) + 1;
      for (let i: number = 0; i < s.board.length - 1; i++) { s.board[i] = this.random(3); }
      if (s.board.every((v: number) => v === s.goalPost)) { s.board[0] = 0; }
      // Exact distance for the three-peg puzzle, from the largest disc down.
      let destination: number = s.goalPost;
      for (let i: number = s.board.length - 1; i >= 0; i--) {
        if (s.board[i] !== destination) { s.minimumMoves += Math.pow(2, i); destination = 3 - s.board[i] - destination; }
      }
    } else if (id === 'peg') {
      s.variant = 1;
      s.cols = 5; s.board = new Array<number>(25).fill(-1);
      // Reverse legal jumps from a single peg guarantees at least one solution.
      for (let r = 0; r < 5; r++) {
        for (let c = 0; c < 5; c++) { if ((r >= 1 && r <= 3) || (c >= 1 && c <= 3)) { s.board[r * 5 + c] = 0; } }
      }
      s.board[12] = 1;
      this.expandPeg(4 + level * 3, new Set<string>());
    } else if (id === 'nonogram') {
      s.variant = 1;
      s.cols = 4 + s.level; s.board = new Array<number>(s.cols * s.cols).fill(0);
      for (let attempt: number = 0; attempt < 80; attempt++) {
        s.target = s.board.map(() => this.random(5) < 3 ? 1 : 0);
        if (s.target.includes(1) && this.deducibleNonogram()) { break; }
      }
      if (!this.deducibleNonogram()) {
        s.target = s.board.map((value: number, i: number) => Math.floor(i / s.cols) === 0 || i % s.cols === 0 ? 1 : 0);
      }
    } else if (id === 'schulte') {
      s.cols = 3 + level; s.board = this.shuffle(new Array<number>(s.cols * s.cols).fill(0).map((v: number, i: number) => i + 1));
      s.answer = 1;
    } else if (id === 'memorysequence') {
      s.cols = 3; s.board = [1, 2, 3, 4, 5, 6, 7, 8, 9];
      s.target = new Array<number>(4 + level * 2).fill(0).map(() => this.random(9) + 1);
    } else if (id === 'reaction') {
      s.cols = 1; s.board = [0];
    } else { this.question(); }
  }

  isQuiz(): boolean { return ['arithmetic', 'compare', 'sequence', 'binary', 'targetsum'].includes(this.state.id); }
  private finish(win: boolean): void {
    const s: CollectionState = this.state;
    s.outcome = win ? 1 : 2;
    if (win && !this.isQuiz()) { s.score = Math.max(10, 1000 + s.level * 200 - s.moves * 5); }
  }
  neighbor(index: number, direction: number): number {
    const s: CollectionState = this.state;
    if (index < 0) { return -1; }
    const r: number = Math.floor(index / s.cols); const c: number = index % s.cols;
    const nr: number = r + [-1, 0, 1, 0][direction]; const nc: number = c + [0, 1, 0, -1][direction];
    return nr < 0 || nc < 0 || nc >= s.cols || nr >= s.board.length / s.cols ? -1 : nr * s.cols + nc;
  }
  private toggle(index: number): void {
    const s: CollectionState = this.state; s.board[index] = 1 - s.board[index];
    for (let d = 0; d < 4; d++) { const n: number = this.neighbor(index, d); if (n >= 0) { s.board[n] = 1 - s.board[n]; } }
  }
  private fill(board: number[], value: number): void {
    const old: number = board[0]; if (old === value) { return; }
    const queue: number[] = [0]; board[0] = value;
    for (let i = 0; i < queue.length; i++) {
      for (let d = 0; d < 4; d++) {
        const n: number = this.neighbor(queue[i], d);
        if (n >= 0 && board[n] === old) { board[n] = value; queue.push(n); }
      }
    }
  }
  floodRegion(board: number[]): number[] {
    const queue: number[] = [0]; const seen: boolean[] = new Array<boolean>(board.length).fill(false); seen[0] = true;
    for (let i = 0; i < queue.length; i++) {
      for (let d = 0; d < 4; d++) {
        const n: number = this.neighbor(queue[i], d);
        if (n >= 0 && !seen[n] && board[n] === board[0]) { seen[n] = true; queue.push(n); }
      }
    }
    return queue;
  }
  private makeMaze(): void {
    const s: CollectionState = this.state; s.board = new Array<number>(s.cols * s.cols).fill(1);
    const stack: number[] = [s.cols + 1]; s.board[stack[0]] = 0;
    while (stack.length > 0) {
      const at: number = stack[stack.length - 1]; const dirs: number[] = this.shuffle([0, 1, 2, 3]);
      let carved: boolean = false;
      for (let j = 0; j < dirs.length; j++) {
        const mid: number = this.neighbor(at, dirs[j]); const end: number = this.neighbor(mid, dirs[j]);
        if (end > s.cols && end < s.board.length - s.cols && end % s.cols > 0 && end % s.cols < s.cols - 1 && s.board[end] === 1) {
          s.board[mid] = 0; s.board[end] = 0; stack.push(end); carved = true; break;
        }
      }
      if (!carved) { stack.pop(); }
    }
    s.cursor = s.cols + 1; s.answer = s.board.length - s.cols - 2;
  }
  /** 回溯逆向跳跃，完整生成指定步数；遇到提前封死的分支会换另一条生成路线。 */
  private expandPeg(remaining: number, failed: Set<string>): boolean {
    if (remaining === 0) { return true; }
    const s: CollectionState = this.state; const key: string = s.board.join(',');
    if (failed.has(key)) { return false; }
    const options: number[][] = [];
    for (let i = 0; i < s.board.length; i++) {
      for (let d = 0; d < 4; d++) {
        const mid: number = this.neighbor(i, d); const end: number = this.neighbor(mid, d);
        if (s.board[i] === 1 && mid >= 0 && end >= 0 && s.board[mid] === 0 && s.board[end] === 0) {
          options.push([i, mid, end]);
        }
      }
    }
    const order: number[] = this.shuffle(options.map((option: number[], index: number) => index));
    for (let i = 0; i < order.length; i++) {
      const pick: number[] = options[order[i]];
      s.board[pick[0]] = 0; s.board[pick[1]] = 1; s.board[pick[2]] = 1;
      if (this.expandPeg(remaining - 1, failed)) { return true; }
      s.board[pick[0]] = 1; s.board[pick[1]] = 0; s.board[pick[2]] = 0;
    }
    failed.add(key); return false;
  }
  tap(index: number, now: number = Date.now()): void {
    const s: CollectionState = this.state;
    if (s.outcome !== 0 || !Number.isInteger(index) || index < 0 || index >= s.board.length) { return; }
    if (s.id === 'reaction') { this.react(now); return; }
    if (s.id === 'lights') {
      this.toggle(index); s.moves++; if (s.board.every((v: number) => v === 0)) { this.finish(true); }
    } else if (s.id === 'maze') {
      if (s.board[index] !== 0) { return; }
      if (![0, 1, 2, 3].some((d: number) => this.neighbor(s.cursor, d) === index)) { return; }
      s.cursor = index; s.moves++; if (index === s.answer) { this.finish(true); }
    } else if (s.id === 'peg') { this.peg(index); }
    else if (s.id === 'nonogram') { const value: number = s.markEmpty ? 2 : 1; s.board[index] = s.board[index] === value ? 0 : value; s.moves++; }
    else if (s.id === 'schulte') {
      s.moves++; if (s.board[index] === s.answer) { s.answer++; }
      if (s.answer > s.board.length) { this.finish(true); }
    } else if (s.id === 'memorysequence' && s.phase === 1) {
      s.moves++; if (s.board[index] !== s.target[s.cursor]) { this.finish(false); }
      else { s.cursor++; if (s.cursor === s.target.length) { this.finish(true); } }
    }
  }
  pegLanding(from: number, direction: number): number {
    const mid: number = this.neighbor(from, direction);
    const end: number = this.neighbor(mid, direction);
    return this.state.board[from] === 1 && mid >= 0 && end >= 0 &&
      this.state.board[mid] === 1 && this.state.board[end] === 0 ? end : -1;
  }
  private peg(index: number): void {
    const s: CollectionState = this.state;
    if (s.board[index] === 1) { s.selected = index; return; }
    if (s.selected < 0 || s.board[index] !== 0) { return; }
    for (let d = 0; d < 4; d++) {
      const mid: number = this.neighbor(s.selected, d);
      if (this.pegLanding(s.selected, d) === index) {
        s.board[s.selected] = 0; s.board[mid] = 0; s.board[index] = 1; s.selected = -1; s.moves++;
        if (s.board.filter((v: number) => v === 1).length === 1) { this.finish(true); return; }
        for (let i = 0; i < s.board.length; i++) {
          for (let dir = 0; dir < 4; dir++) {
            if (this.pegLanding(i, dir) >= 0) { return; }
          }
        }
        this.finish(false); return;
      }
    }
  }
  choose(index: number): void {
    const s: CollectionState = this.state;
    if (s.outcome !== 0 || index < 0 || index >= s.choices.length || !Number.isInteger(index)) { return; }
    const value: number = s.choices[index];
    if (s.id === 'hanoi') {
      const top: number = s.board.indexOf(value);
      if (s.selected < 0) { if (top >= 0) { s.selected = value; } return; }
      const disc: number = s.board.indexOf(s.selected);
      if (s.selected === value) { s.selected = -1; return; }
      if (top < 0 || disc < top) { s.board[disc] = value; s.moves++; s.selected = -1; }
      if (s.board.every((v: number) => v === s.goalPost)) { this.finish(true); }
    } else if (s.id === 'flood') {
      const old: number = s.board[0]; if (old === value) { return; }
      this.fill(s.board, value);
      s.moves++;
      if (s.board.every((v: number) => v === value)) { this.finish(true); }
      else if (s.moves >= s.answer) { this.finish(false); }
    } else if (this.isQuiz()) {
      s.moves++; if (value === s.answer) { s.score += 100 * (s.level + 1); }
      s.round++; if (s.round >= 10) { s.outcome = s.score >= 600 * (s.level + 1) ? 1 : 2; } else { this.question(); }
    }
  }
  action(): void {
    const s: CollectionState = this.state; if (s.outcome !== 0) { return; }
    if (s.id === 'memorysequence') { s.phase = 1; }
    if (s.id === 'nonogram') {
      s.moves++;
      for (let axis = 0; axis < 2; axis++) {
        for (let i = 0; i < s.cols; i++) {
          if (this.clue(s.board, i, axis === 1) !== this.clue(s.target, i, axis === 1)) { return; }
        }
      }
      this.finish(true);
    }
  }
  clue(values: number[], line: number, column: boolean): string {
    const groups: number[] = []; let count: number = 0;
    for (let i = 0; i <= this.state.cols; i++) {
      const value: number = i === this.state.cols ? 0 : values[column ? i * this.state.cols + line : line * this.state.cols + i];
      if (value === 1) { count++; } else if (count > 0) { groups.push(count); count = 0; }
    }
    return groups.length > 0 ? groups.join(' ') : '0';
  }
  startNonogramWithTarget(level: number, target: number[]): void {
    this.state = new CollectionState();
    const s: CollectionState = this.state;
    s.id = 'nonogram';
    s.level = level;
    s.variant = 1;
    s.cols = 4 + level;
    s.board = new Array<number>(s.cols * s.cols).fill(0);
    s.target = target.slice();
  }

  /** Propagate only cells shared by every remaining row/column pattern; no guessing. */
  deducibleNonogram(): boolean {
    return isDeducibleNonogram(this.state.target, this.state.cols);
  }
  private question(): void {
    const s: CollectionState = this.state; const a: number = this.random(10 + s.level * 15) + 1;
    const b: number = this.random(9) + 1; s.phase = 0; s.board = []; s.target = [];
    if (s.id === 'arithmetic') {
      const op: number = this.random(3);
      s.answer = op === 0 ? a + b : op === 1 ? a - b : a * b;
      s.prompt = a + [' + ', ' − ', ' × '][op] + b + ' = ?';
    } else if (s.id === 'compare') {
      s.answer = this.random(3) - 1;
      const gap: number = 1 + this.random(3 + s.level * 3);
      const left: number = a + b + (s.answer === 1 ? gap : 0);
      const right: number = a + b + (s.answer === -1 ? gap : 0);
      const leftPart: number = 1 + this.random(left - 1);
      const rightPart: number = 1 + this.random(right - 1);
      s.prompt = '(' + leftPart + ' + ' + (left - leftPart) + ')  ?  (' + rightPart + ' + ' + (right - rightPart) + ')';
      s.choices = [-1, 0, 1]; return;
    } else if (s.id === 'sequence') {
      const step: number = b; s.target = [a, a + step, a + step * 2, a + step * 3];
      if (s.level === 2 && this.random(2) === 0) { s.target = [b, b * 2, b * 4, b * 8]; s.answer = b * 16; }
      else { s.answer = a + step * 4; }
      s.prompt = s.target.join(' · ') + ' · ?';
    } else if (s.id === 'binary') { s.answer = this.random(16 * (s.level + 1)); s.prompt = s.answer.toString(2) + '₂ = ?₁₀'; }
    else if (s.id === 'targetsum') {
      s.target = [a, b, this.random(15) + 1]; s.answer = s.target[2];
      s.prompt = a + ' + ' + b + ' + ? = ' + (a + b + s.answer);
    }
    s.choices = [s.answer];
    const offsets: number[] = [];
    const minChoice: number = s.id === 'targetsum' ? 1 : s.id === 'binary' ? 0 : Number.NEGATIVE_INFINITY;
    for (let offset = -9; offset <= 9; offset++) {
      if (offset !== 0 && s.answer + offset >= minChoice) { offsets.push(offset); }
    }
    this.shuffle(offsets);
    for (let i = 0; i < 3 && i < offsets.length; i++) { s.choices.push(s.answer + offsets[i]); }
    let extra: number = 10;
    while (s.choices.length < 4) {
      if (!s.choices.includes(s.answer + extra)) { s.choices.push(s.answer + extra); }
      extra++;
    }
    this.shuffle(s.choices);
  }
  private react(now: number): void {
    const s: CollectionState = this.state;
    if (s.phase === 0) { s.phase = 1; s.signalAt = now + 1500 + this.random(2500); }
    else if (s.phase === 1) { s.outcome = 2; }
    else {
      const elapsed: number = Math.max(0, now - s.signalAt);
      s.answer = elapsed; s.score = Math.max(0, 2000 - elapsed); s.outcome = 1;
    }
  }
  tick(now: number): void {
    const s: CollectionState = this.state;
    if (s.id === 'reaction' && s.outcome === 0 && s.phase === 1 && now >= s.signalAt) {
      s.phase = 2; s.signalAt = now;
    }
  }
}
