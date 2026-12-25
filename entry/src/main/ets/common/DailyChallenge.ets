import { GameDifficulty } from './GameDifficulty';

export const DAILY_CHALLENGE_GAMES: string[] = ['sudoku', 'minesweeper', 'sokoban', '2048', 'match3'];
const DATE_KEY_PATTERN: RegExp = /^\d{4}-\d{2}-\d{2}$/;

/** Deterministic offline daily challenge definition for one local calendar date. */
export class DailyChallengeSpec {
  dateKey: string;
  gameId: string;
  seed: number;
  difficulty: GameDifficulty;
  targetScore: number;
  dayIndex: number;

  constructor(
    dateKey: string,
    gameId: string,
    seed: number,
    difficulty: GameDifficulty,
    targetScore: number,
    dayIndex: number
  ) {
    this.dateKey = dateKey;
    this.gameId = gameId;
    this.seed = seed;
    this.difficulty = difficulty;
    this.targetScore = targetScore;
    this.dayIndex = dayIndex;
  }
}

export class DailyCalendarCell {
  day: number;
  dateKey: string;
  completed: boolean;
  isToday: boolean;
  isFuture: boolean;

  constructor(day: number, dateKey: string, completed: boolean, isToday: boolean, isFuture: boolean) {
    this.day = day;
    this.dateKey = dateKey;
    this.completed = completed;
    this.isToday = isToday;
    this.isFuture = isFuture;
  }
}

export function formatDailyDateKey(date: Date): string {
  const y: string = date.getFullYear().toString();
  const m: string = (date.getMonth() + 1).toString().padStart(2, '0');
  const d: string = date.getDate().toString().padStart(2, '0');
  return y + '-' + m + '-' + d;
}

export function isValidDailyDateKey(key: string): boolean {
  if (!DATE_KEY_PATTERN.test(key)) { return false; }
  const parts: string[] = key.split('-');
  const y: number = Number(parts[0]);
  const m: number = Number(parts[1]);
  const d: number = Number(parts[2]);
  if (!Number.isInteger(y) || !Number.isInteger(m) || !Number.isInteger(d)) { return false; }
  if (y < 2000 || y > 2200 || m < 1 || m > 12 || d < 1 || d > 31) { return false; }
  const check: Date = new Date(y, m - 1, d);
  return check.getFullYear() === y && check.getMonth() === m - 1 && check.getDate() === d;
}

function hashDateSeed(dateKey: string): number {
  let hash: number = 2166136261;
  for (let i: number = 0; i < dateKey.length; i++) {
    hash = hash ^ dateKey.charCodeAt(i);
    hash = Math.imul(hash, 16777619) >>> 0;
  }
  const bounded: number = (hash % 2147483645) + 1;
  return bounded;
}

export function dailyChallengeForDate(dateKey: string): DailyChallengeSpec {
  const safeKey: string = isValidDailyDateKey(dateKey) ? dateKey : formatDailyDateKey(new Date());
  const parts: string[] = safeKey.split('-');
  const y: number = Number(parts[0]);
  const m: number = Number(parts[1]) - 1;
  const d: number = Number(parts[2]);
  const dayIndex: number = Math.floor(Date.UTC(y, m, d) / 86400000);
  const gameIndex: number = ((dayIndex % DAILY_CHALLENGE_GAMES.length) + DAILY_CHALLENGE_GAMES.length) % DAILY_CHALLENGE_GAMES.length;
  const gameId: string = DAILY_CHALLENGE_GAMES[gameIndex];
  const weekday: number = new Date(y, m, d).getDay();
  const isWeekend: boolean = weekday === 0 || weekday === 6;
  const difficulty: GameDifficulty = isWeekend && (gameId === 'sudoku' || gameId === 'sokoban')
    ? GameDifficulty.HARD
    : GameDifficulty.NORMAL;
  const targetScore: number = gameId === '2048' ? 1024 : gameId === 'match3' ? 1200 : 0;
  return new DailyChallengeSpec(safeKey, gameId, hashDateSeed(safeKey), difficulty, targetScore, dayIndex);
}

export function dailyChallengeForToday(nowMs: number = Date.now()): DailyChallengeSpec {
  return dailyChallengeForDate(formatDailyDateKey(new Date(nowMs)));
}

export function dailyChallengeStreak(completedDates: string[], todayKey: string): number {
  if (completedDates.length === 0 || !isValidDailyDateKey(todayKey)) { return 0; }
  const set: Set<string> = new Set<string>(completedDates);
  const parts: string[] = todayKey.split('-');
  let cursor: Date = new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
  if (!set.has(formatDailyDateKey(cursor))) {
    cursor = new Date(cursor.getFullYear(), cursor.getMonth(), cursor.getDate() - 1);
    if (!set.has(formatDailyDateKey(cursor))) { return 0; }
  }
  let streak: number = 0;
  while (set.has(formatDailyDateKey(cursor))) {
    streak++;
    cursor = new Date(cursor.getFullYear(), cursor.getMonth(), cursor.getDate() - 1);
  }
  return streak;
}

export function dailyChallengeMonthCount(completedDates: string[], year: number, monthIndex0: number): number {
  const prefix: string = year.toString() + '-' + (monthIndex0 + 1).toString().padStart(2, '0') + '-';
  const seen: Set<string> = new Set<string>();
  for (let i: number = 0; i < completedDates.length; i++) {
    const key: string = completedDates[i];
    if (key.startsWith(prefix) && isValidDailyDateKey(key)) {
      seen.add(key);
    }
  }
  return seen.size;
}

/** 0 = none (<7), 1 = bronze (>=7), 2 = silver (>=15), 3 = gold (>=25). */
export function dailyChallengeMonthlyMedal(completedCount: number): number {
  if (completedCount >= 25) { return 3; }
  if (completedCount >= 15) { return 2; }
  if (completedCount >= 7) { return 1; }
  return 0;
}

export function dailyChallengeMonthCells(
  year: number,
  monthIndex0: number,
  completedDates: string[],
  todayKey: string
): DailyCalendarCell[] {
  const completed: Set<string> = new Set<string>(completedDates);
  const firstWeekday: number = new Date(year, monthIndex0, 1).getDay();
  const daysInMonth: number = new Date(year, monthIndex0 + 1, 0).getDate();
  const cells: DailyCalendarCell[] = [];
  for (let i: number = 0; i < firstWeekday; i++) {
    cells.push(new DailyCalendarCell(0, '', false, false, false));
  }
  for (let day: number = 1; day <= daysInMonth; day++) {
    const key: string = year.toString() + '-' + (monthIndex0 + 1).toString().padStart(2, '0') + '-' + day.toString().padStart(2, '0');
    cells.push(new DailyCalendarCell(day, key, completed.has(key), key === todayKey, key > todayKey));
  }
  return cells;
}

/** Transient launch handoff from home/profile into the target game page. */
class DailyChallengeLaunch {
  private pending: DailyChallengeSpec | null = null;

  prepare(spec: DailyChallengeSpec): void {
    this.pending = spec;
  }

  take(gameId: string): DailyChallengeSpec | null {
    if (this.pending === null || this.pending.gameId !== gameId) { return null; }
    const spec: DailyChallengeSpec = this.pending;
    this.pending = null;
    return spec;
  }

  clear(): void {
    this.pending = null;
  }
}

export const dailyChallengeSession: DailyChallengeLaunch = new DailyChallengeLaunch();
