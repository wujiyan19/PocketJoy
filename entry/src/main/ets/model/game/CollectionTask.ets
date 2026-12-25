import { generateNonogramTarget } from './CollectionModel';

/** Runs off the UI thread; accepts and returns plain primitives / flat number[]. */
@Concurrent
export function generateNonogramTask(level: number, seed: number): number[] {
  return generateNonogramTarget(level, seed);
}
