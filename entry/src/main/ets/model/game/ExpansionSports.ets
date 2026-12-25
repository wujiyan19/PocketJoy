import { ExpansionPieceKind } from './ExpansionStateCodes';
import { ExpansionState, ExpansionPiece } from './ExpansionState';
import { RandomSource } from './RandomSource';
import { ContinuationValidation as V } from '../../common/GameSessionTransfer';
import { DriftLevels } from './ToyLevelRules';

export const SPORTS_IDS: string[] = ['pingpong', 'drift', 'hillclimb', 'airhockey'];
export class ExpansionSports {
  private random: RandomSource;
  constructor(random: RandomSource) { this.random = random; }
  realtime(id: string): boolean { return SPORTS_IDS.includes(id); }
  private piece(s: ExpansionState, kind: number, x: number, y: number, r: number = 14): ExpansionPiece {
    const p: ExpansionPiece = new ExpansionPiece(); p.id = s.serial++; p.kind = kind; p.x = x; p.y = y; p.r = r; s.pieces.push(p); return p;
  }
  terrain(x: number, s: ExpansionState | null = null): number {
    if (s !== null && s.id === 'hillclimb' && s.variant >= 1) {
      return 315 + Math.sin((x + s.board[0]) / s.board[4]) * s.board[2] + Math.sin((x + s.board[1]) / s.board[5]) * s.board[3];
    }
    return 320 + Math.sin(x / 85) * 35 + Math.sin(x / 210) * 25;
  }
  start(s: ExpansionState): void {
    s.cols = 6; s.rows = 6; s.data = [0, 0];
    const ball: ExpansionPiece = this.piece(s, ['drift', 'hillclimb'].includes(s.id) ? ExpansionPieceKind.Vehicle : ExpansionPieceKind.Ball, 180, 390); ball.color = 1;
    if (s.id === 'pingpong' || s.id === 'airhockey') {
      ball.y = 230; ball.r = s.id === 'airhockey' ? 12 : 8; ball.vx = 80; ball.vy = 170;
      const human: ExpansionPiece = this.piece(s, ExpansionPieceKind.Paddle, 180, 420, s.id === 'airhockey' ? 24 : 0); human.w = 84; human.h = 12;
      const bot: ExpansionPiece = this.piece(s, ExpansionPieceKind.Paddle, 180, 40, s.id === 'airhockey' ? 24 : 0); bot.w = 84; bot.h = 12; bot.owner = 1; s.goal = s.id === 'airhockey' ? 5 : 7;
    } else if (s.id === 'drift') { DriftLevels.start(s, this.random); }
    else {
      s.variant = s.level === 0 ? 1 : 2;
      const shortestWave: number = s.level === 0 ? 90 : s.level === 1 ? 24 : 23;
      const waveVariation: number = s.level === 0 ? 41 : 5;
      s.board = [Math.floor(this.random.next() * 600), Math.floor(this.random.next() * 800),
        22 + s.level * 6, 15 + s.level * 4, shortestWave + Math.floor(this.random.next() * waveVariation), 180 + Math.floor(this.random.next() * 81)];
      ball.x = 35; ball.y = this.terrain(35, s) - 16; s.data = [100, 0]; s.goal = 1200 + s.level * 300;
    }
  }
  activate(s: ExpansionState): void { if (this.realtime(s.id)) { s.phase = 1; } }
  tap(s: ExpansionState, at: number): void {
    if (s.phase === 0) { return; } const p: ExpansionPiece = s.pieces[0];
    if (s.id === 'drift' && at === 0) { p.vx *= -1; s.moves++; }
    if (s.id === 'hillclimb' && at < 3) { s.selected = at === 2 ? -1 : at; }
  }
  release(s: ExpansionState): void {
    if (s.id === 'hillclimb') { s.selected = -1; }
    if (s.id === 'airhockey') { s.pieces[1].vx = 0; s.pieces[1].vy = 0; }
  }
  aim(s: ExpansionState, x: number, y: number): void {
    if (['drift', 'hillclimb'].includes(s.id)) { return; }
    if (s.phase === 0) { return; } const p: ExpansionPiece = s.pieces[1]; const nx: number = Math.max(s.id === 'pingpong' ? 42 : 25, Math.min(s.id === 'pingpong' ? 318 : 335, x));
    const ny: number = s.id === 'pingpong' ? 420 : Math.max(245, Math.min(430, y));
    const velocityScale: number = s.id === 'airhockey' ? 1 / Math.max(0.016, p.age) : 8;
    p.vx = Math.max(-450, Math.min(450, (nx - p.x) * velocityScale));
    p.vy = Math.max(-450, Math.min(450, (ny - p.y) * velocityScale));
    if (s.id === 'airhockey') { p.age = 0; }
    p.x = nx; p.y = ny;
  }
  private point(s: ExpansionState, human: boolean): void {
    s.data[human ? 0 : 1]++; const ball: ExpansionPiece = s.pieces[0]; ball.x = 180; ball.y = 230; ball.vx = 70; ball.vy = human ? 160 : -160;
    s.score = s.data[0] * 200; if (s.data[0] >= s.goal || s.data[1] >= s.goal) { s.outcome = s.data[0] >= s.goal ? 1 : 2; }
  }
  private racket(s: ExpansionState, dt: number): void {
    const ball: ExpansionPiece = s.pieces[0]; const bot: ExpansionPiece = s.pieces[2]; const oldX: number = bot.x; const oldY: number = bot.y;
    let targetX: number = ball.x;
    if (s.id === 'airhockey' && ball.y < bot.y && Math.abs(ball.x - bot.x) < 36) {
      targetX = ball.x < 180 ? ball.x + 42 : ball.x - 42;
    }
    bot.x += Math.max(-(130 + s.level * 35) * dt, Math.min((130 + s.level * 35) * dt, targetX - bot.x));
    if (s.id === 'airhockey') {
      const human: ExpansionPiece = s.pieces[1];
      // Touch moves arrive less often than physics ticks. Keep the impulse for one input interval.
      human.age = Math.min(0.04, human.age + dt);
      if (human.age >= 0.04) { human.vx = 0; human.vy = 0; }
      const targetY: number = ball.y < bot.y ? Math.max(25, ball.y - 24) : Math.max(30, Math.min(200, ball.y - 26));
      bot.y += Math.max(-90 * dt, Math.min(90 * dt, targetY - bot.y));
    }
    bot.vx = (bot.x - oldX) / dt; bot.vy = (bot.y - oldY) / dt;
    ball.x += ball.vx * dt; ball.y += ball.vy * dt;
    if (ball.x < ball.r + 10 || ball.x > 350 - ball.r) { ball.x = Math.max(ball.r + 10, Math.min(350 - ball.r, ball.x)); ball.vx *= -1; }
    if (s.id === 'pingpong') {
      s.pieces.slice(1).forEach((p: ExpansionPiece) => {
        if (Math.abs(ball.x - p.x) <= p.w / 2 + ball.r && Math.abs(ball.y - p.y) <= ball.r + p.h / 2 && (p.owner === 1 ? ball.vy < 0 : ball.vy > 0)) {
          ball.vy = (p.owner === 1 ? 1 : -1) * Math.min(330, Math.abs(ball.vy) + 12); ball.vx = (ball.x - p.x) * 5; ball.y = p.y + (p.owner === 1 ? 1 : -1) * (ball.r + p.h / 2 + 1);
        }
      });
      if (ball.y < 0) { this.point(s, true); } else if (ball.y > 460) { this.point(s, false); }
    } else {
      s.pieces.slice(1).forEach((p: ExpansionPiece) => {
        const dx: number = ball.x - p.x; const dy: number = ball.y - p.y; const d: number = Math.max(1, Math.hypot(dx, dy));
        if (d < p.r + ball.r) { ball.x = p.x + dx / d * (p.r + ball.r); ball.y = p.y + dy / d * (p.r + ball.r); ball.vx = Math.max(-450, Math.min(450, dx / d * 240 + p.vx * 0.5)); ball.vy = Math.max(-450, Math.min(450, dy / d * 240 + p.vy * 0.5)); }
      });
      if (ball.y < 10 || ball.y > 450) { if (ball.x > 125 && ball.x < 235) { this.point(s, ball.y < 10); } else { ball.y = Math.max(10, Math.min(450, ball.y)); ball.vy *= -1; } }
    }
  }
  private race(s: ExpansionState, dt: number): void {
    const car: ExpansionPiece = s.pieces[0];
    if (s.id === 'drift') {
      DriftLevels.step(s, dt);
    } else {
      const previousGround: number = this.terrain(car.x, s) - 16;
      const slope: number = (this.terrain(car.x + 2, s) - this.terrain(car.x - 2, s)) / 4;
      car.vx = Math.max(0, Math.min(145, car.vx + (s.selected === 0 ? 85 : s.selected === 1 ? -180 : -15) * dt + slope * 50 * dt)); car.x += car.vx * dt;
      const ground: number = this.terrain(car.x, s) - 16;
      if (s.variant === 2) {
        car.vy += 500 * dt; car.y += car.vy * dt;
        if (car.y >= ground) {
          const groundVelocity: number = slope * car.vx;
          if (car.vy - groundVelocity > (s.level === 1 ? 140 : 110)) { s.outcome = 2; }
          car.y = ground; car.vy = groundVelocity;
        }
      } else if (car.y >= previousGround - 1 && ground <= car.y + 3) { car.y = ground; car.vy = Math.min(0, slope * car.vx); }
      else { car.vy += 500 * dt; car.y += car.vy * dt; if (car.y >= ground) { if (car.vy > 330) { s.outcome = 2; } car.y = ground; car.vy = 0; } }
      s.data[0] = Math.max(0, 100 - Math.floor(s.time * 1.1)); s.score = Math.floor(car.x);
      if (s.outcome === 0 && car.x >= s.goal) { s.outcome = 1; s.score += 500; } else if (s.data[0] === 0) { s.outcome = 2; }
    }
  }
  step(s: ExpansionState, dt: number): void {
    s.time += dt;
    if (s.id === 'pingpong' || s.id === 'airhockey') { this.racket(s, dt); } else { this.race(s, dt); }
    s.pieces = s.pieces.filter((p: ExpansionPiece) => p.alive);
  }
  valid(s: ExpansionState): boolean {
    if (!SPORTS_IDS.includes(s.id) || s.piles.length !== 0 || s.target.length !== 0 || s.tray.length !== 0) { return false; }
    if (s.cols !== 6 || s.rows !== 6 || (s.id === 'hillclimb' && (s.variant === 1 || s.variant === 2) ? !V.numbers(s.board, 6, 0, 800) || s.board[4] < (s.variant === 1 ? 90 : 23) || s.board[5] < 180 : s.id !== 'drift' && s.board.length !== 0) ||
      !V.numbers(s.data, s.id === 'drift' ? (DriftLevels.modern(s) ? 5 : 3) : 2, 0, s.id === 'drift' ? 1000000 : 10000)) { return false; }
    if (s.pieces.length === 0 || s.pieces.some((p: ExpansionPiece) => !p.alive || p.id >= s.serial || p.kind < 26 || p.kind > 44 || p.x < -40 || p.x > 1900 || p.y < -40 || p.y > 490 || p.r < 0 || p.r > 30)) { return false; }
    if (s.id === 'drift' && !DriftLevels.valid(s)) { return false; }
    if (s.id === 'pingpong' || s.id === 'airhockey') { return s.pieces.length === 3 && s.pieces[0].kind === ExpansionPieceKind.Ball && s.pieces.slice(1).every((p: ExpansionPiece) => p.kind === ExpansionPieceKind.Paddle) && s.goal === (s.id === 'pingpong' ? 7 : 5) && s.data[0] <= s.goal && s.data[1] <= s.goal; }
    return s.pieces.length === 1 && s.pieces[0].kind === ExpansionPieceKind.Vehicle && s.goal === (s.id === 'drift' ? 30 + s.level * 10 : 1200 + s.level * 300) && (s.id !== 'hillclimb' || s.data[0] <= 100);
  }
}
