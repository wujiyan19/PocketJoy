import { ExpansionState, ExpansionPiece } from './ExpansionState';
import { RandomSource } from './RandomSource';
import { ContinuationValidation as V } from '../../common/GameSessionTransfer';

export const BRAIN_IDS: string[] = ['picturepuzzle', 'beatjump', 'melody'];
export class ExpansionBrain {
  private random: RandomSource;
  constructor(random: RandomSource) { this.random = random; }
  realtime(id: string): boolean { return ['beatjump', 'melody'].includes(id); }
  private pick(n: number): number { return Math.min(n - 1, Math.max(0, Math.floor(this.random.next() * n))); }
  private shuffle(values: number[]): void { for (let i: number = values.length - 1; i > 0; i--) { const j: number = this.pick(i + 1); const t: number = values[i]; values[i] = values[j]; values[j] = t; } }
  private piece(s: ExpansionState, kind: number, x: number, y: number, r: number): ExpansionPiece {
    const p: ExpansionPiece = new ExpansionPiece(); p.id = s.serial++; p.kind = kind; p.x = x; p.y = y; p.r = r; s.pieces.push(p); return p;
  }
  start(s: ExpansionState): void {
    if (s.id === 'picturepuzzle') {
      s.variant = this.pick(4);
      s.cols = 3 + s.level; s.rows = s.cols; s.goal = s.cols * s.cols; s.board = new Array<number>(s.goal).fill(0).map((v: number, i: number) => i); this.shuffle(s.board);
      if (s.board.every((v: number, i: number) => v === i)) { s.board.reverse(); } return;
    }
    s.cols = 6; s.rows = 6;
    s.goal = s.id === 'melody' ? 5 : 16 + s.level * 8; s.target = new Array<number>(s.id === 'melody' ? 3 : s.goal).fill(0).map(() => this.pick(s.id === 'melody' ? 4 : 3)); s.data = [0, 0];
    if (s.id === 'beatjump') { const p: ExpansionPiece = this.piece(s, 58, 180, 350, 18); p.owner = 1; s.cooldown = 1.2; }
  }
  activate(s: ExpansionState): void {
    if (!this.realtime(s.id)) { return; }
    s.phase = 1; if (s.id === 'melody') { s.cursor = 0; s.data[0] = 0; s.cooldown = 0; s.selected = -1; }
  }
  tap(s: ExpansionState, at: number): void {
    if (s.id === 'picturepuzzle') {
      if (at >= s.board.length) { return; } if (s.selected < 0) { s.selected = at; return; } if (at === s.selected) { s.selected = -1; return; }
      const temp: number = s.board[at]; s.board[at] = s.board[s.selected]; s.board[s.selected] = temp; s.selected = -1; s.moves++;
      if (s.board.every((v: number, i: number) => v === i)) { s.outcome = 1; s.score = Math.max(100, 2000 - s.moves * 20); } return;
    }
    if (s.id === 'melody') {
      if (at === 900 && s.phase === 0) { this.activate(s); return; } if (s.phase !== 0 || at >= 4 || s.cursor < s.target.length) { return; }
      s.selected = at;
      if (at !== s.target[s.data[0]]) { s.errors++; if (s.errors === 3) { s.outcome = 2; } else { this.activate(s); } return; }
      s.data[0]++; if (s.data[0] === s.target.length) { s.moves++; s.score += s.target.length * 100; if (s.moves === s.goal) { s.outcome = 1; } else { s.target.push(this.pick(4)); this.activate(s); } } return;
    }
    if (s.id === 'beatjump' && s.phase === 1 && at < 3) {
      if (Math.abs(s.cooldown) > 0.18 || at !== s.target[s.cursor]) { s.errors++; }
      else { const p: ExpansionPiece = s.pieces[0]; p.vx = (60 + at * 120 - p.x) / 0.5; p.vy = -260; p.owner = at; s.moves++; s.score += 100 + Math.round((0.18 - Math.abs(s.cooldown)) * 500); }
      s.cursor++; s.cooldown = 0.95 - s.level * 0.1; this.beatEnd(s);
    }
  }
  private beatEnd(s: ExpansionState): void { if (s.errors >= 5) { s.errors = 5; s.outcome = 2; } else if (s.cursor >= s.goal) { s.outcome = 1; } }
  step(s: ExpansionState, dt: number): void {
    s.time += dt;
    if (s.id === 'melody') {
      s.cooldown = Math.max(0, s.cooldown - dt);
      if (s.cooldown === 0) { if (s.cursor < s.target.length) { s.selected = s.target[s.cursor++]; s.data[1]++; s.cooldown = 0.55; } else { s.phase = 0; s.selected = -1; } }
    } else {
      s.cooldown -= dt; const p: ExpansionPiece = s.pieces[0]; p.vy += 1040 * dt; p.y += p.vy * dt; p.x += p.vx * dt;
      if (p.y >= 350) { p.y = 350; p.vy = 0; p.vx = 0; p.x = 60 + p.owner * 120; }
      if (s.cooldown < -0.18) { s.errors++; s.cursor++; s.cooldown = 0.95 - s.level * 0.1; this.beatEnd(s); }
    }
  }
  valid(s: ExpansionState): boolean {
    if (!BRAIN_IDS.includes(s.id) || s.piles.length !== 0) { return false; }
    if (s.id === 'picturepuzzle') { return s.data.length === 0 && V.integer(s.variant ?? 0, 0, 3) && s.cols === 3 + s.level && s.rows === s.cols && s.goal === s.cols * s.cols && V.numbers(s.board, s.goal, 0, s.goal - 1) && new Set<number>(s.board).size === s.goal && s.selected < s.goal && s.target.length === 0 && s.tray.length === 0 && s.phase === 0 && s.pieces.length === 0; }
    if (s.cols !== 6 || s.rows !== 6 || s.pieces.some((p: ExpansionPiece) => p.id >= s.serial || !p.alive || p.kind < 55 || p.kind > 58 || p.x < -20 || p.x > 380 || p.y < -20 || p.y > 460)) { return false; }
    if (!V.numbers(s.data, 2, 0, 10000) || s.board.length !== 0 || s.tray.length !== 0) { return false; }
    if (s.id === 'melody') { return s.goal === 5 && s.moves <= 5 && s.errors <= 3 && s.pieces.length === 0 && s.target.length >= 3 && s.target.length <= 7 && V.numbers(s.target, s.target.length, 0, 3) && s.cursor <= s.target.length && s.data[0] <= s.target.length && s.selected < 4; }
    return s.goal === 16 + s.level * 8 && V.numbers(s.target, s.goal, 0, 2) && s.cursor <= s.goal && s.errors <= 5 && s.pieces.length === 1 && s.pieces[0].kind === 58;
  }
}
