import { ExpansionState, ExpansionPiece } from './ExpansionState';
import { RandomSource } from './RandomSource';

export class ExpansionArcade {
  private random: RandomSource;
  constructor(random: RandomSource) { this.random = random; }
  private pick(n: number): number { return Math.min(n - 1, Math.max(0, Math.floor(this.random.next() * n))); }
  start(s: ExpansionState): void {
    s.goal = 32 + s.level * 8;
    s.target = new Array<number>(s.goal).fill(0).map(() => this.pick(4));
  }
  activate(s: ExpansionState): void { s.phase = 1; }
  tap(s: ExpansionState, index: number): void {
    if (s.phase === 0 || index > 3) { return; }
    let chosen: ExpansionPiece | undefined = undefined;
    for (let i: number = 0; i < s.pieces.length; i++) {
      const p: ExpansionPiece = s.pieces[i];
      if (p.owner === index && Math.abs(p.y - 400) <= 38 && (!chosen || p.y > chosen.y)) { chosen = p; }
    }
    if (chosen) { chosen.alive = false; s.score += Math.abs(chosen.y - 400) < 12 ? 150 : 100; s.moves++; }
    else { s.errors++; if (s.errors >= 5) { s.outcome = 2; } }
  }
  step(s: ExpansionState, dt: number): void {
    s.time += dt; s.cooldown = Math.max(0, s.cooldown - dt);
    if (s.cooldown <= 0 && s.cursor < s.target.length) {
      const note: ExpansionPiece = new ExpansionPiece(); note.id = s.serial++; note.kind = 18; note.owner = s.target[s.cursor]; note.color = note.owner + 1;
      note.x = 45 + note.owner * 90; note.y = -20; note.r = 20; s.pieces.push(note); s.cursor++; s.cooldown = 0.68 - s.level * 0.08;
    }
    s.pieces.forEach((p: ExpansionPiece) => { p.y += (150 + s.level * 30) * dt; if (p.alive && p.y > 442) { p.alive = false; s.errors++; } });
    s.pieces = s.pieces.filter((p: ExpansionPiece) => p.alive);
    if (s.errors >= 5) { s.outcome = 2; }
    else if (s.cursor >= s.target.length && s.pieces.length === 0) { s.outcome = 1; }
  }
}
