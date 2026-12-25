import { ExpansionState } from './ExpansionState';
import { ExpansionChess } from './ExpansionChess';
import { ExpansionScrews } from './ExpansionScrews';
import { SeededRandom } from './RandomSource';

/** Worker-safe Chess/Xiangqi AI search; exchanges only primitives and flat arrays. */
@Concurrent
export function computeChessMoveTask(
  id: string,
  level: number,
  variant: number,
  board: number[],
  data: number[],
  target: number[],
  cursor: number,
  seed: number
): number[] {
  const s: ExpansionState = new ExpansionState();
  s.id = id;
  s.level = level;
  s.variant = variant;
  s.cols = id === 'xiangqi' ? 9 : 8;
  s.rows = id === 'xiangqi' ? 10 : 8;
  s.goal = 1;
  s.board = board.slice();
  s.data = data.slice();
  s.target = target.slice();
  s.cursor = cursor;
  const chess: ExpansionChess = new ExpansionChess(new SeededRandom(seed));
  return chess.findComputerMove(s);
}

/** Worker-safe hard ScrewOut planning seed search. */
@Concurrent
export function findScrewOutSeedTask(level: number, initialSeed: number): number {
  return ExpansionScrews.findHardSeed(level, initialSeed);
}
