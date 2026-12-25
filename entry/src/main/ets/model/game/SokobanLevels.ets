// Maps use standard Sokoban symbols for walls, player, boxes and goals.
// A/a is the marked box and its goal. Arrows constrain the direction of entry.
export interface SokobanLevel {
  rows: string[];
  minPushes: number;
  minMoves: number;
}

export const SOKOBAN_LEVELS: SokobanLevel[] = [
  // Fill the deep goal first. The second board blocks the original approach with a third box.
  { minPushes: 7, minMoves: 17, rows: [
    '#######',
    '#..   #',
    '###$  #',
    '# @ $ #',
    '#     #',
    '#######',
    '#######'
  ] },
  { minPushes: 9, minMoves: 21, rows: [
    '#######',
    '#..   #',
    '###$  #',
    '#.@$$ #',
    '#     #',
    '#######',
    '#######'
  ] },
  { minPushes: 10, minMoves: 26, rows: [
    '#######',
    '#  #  #',
    '#  $$ #',
    '#     #',
    '#.@   #',
    '#.   ##',
    '#######'
  ] },
  { minPushes: 11, minMoves: 28, rows: [
    '#######',
    '#     #',
    '##@$  #',
    '#.  $##',
    '#.    #',
    '## $ .#',
    '#######'
  ] },
  // Route the player through one-way tiles, then move boxes through them.
  { minPushes: 12, minMoves: 32, rows: [
    '#######',
    '# .#  #',
    '#  $@##',
    '#. $> #',
    '# $   #',
    '#.## ##',
    '#######'
  ] },
  { minPushes: 13, minMoves: 38, rows: [
    '#######',
    '#  @###',
    '## $ ##',
    '#^ $  #',
    '# $  .#',
    '##  ..#',
    '#######'
  ] },
  { minPushes: 15, minMoves: 45, rows: [
    '#######',
    '#     #',
    '# $@ .#',
    '# $ ^ #',
    '### $.#',
    '###  .#',
    '#######'
  ] },
  { minPushes: 16, minMoves: 53, rows: [
    '#######',
    '#     #',
    '# $  ##',
    '#$ ^ <#',
    '# #$ .#',
    '#. @ .#',
    '#######'
  ] },
  // Stage boxes around the marked pair and combine this with one-way routing.
  { minPushes: 18, minMoves: 58, rows: [
    '#######',
    '#     #',
    '#  $@ #',
    '#  $  #',
    '###A ##',
    '#.a . #',
    '#######'
  ] },
  { minPushes: 19, minMoves: 65, rows: [
    '#######',
    '#   $.#',
    '#  A  #',
    '## $#@#',
    '#  . ##',
    '#. $ a#',
    '#######'
  ] },
  { minPushes: 22, minMoves: 72, rows: [
    '#######',
    '#a@.$.#',
    '#v$ $ #',
    '# A   #',
    '# v#  #',
    '#  .###',
    '#######'
  ] },
  { minPushes: 25, minMoves: 89, rows: [
    '#######',
    '#a .$.#',
    '#.< $@#',
    '# A#  #',
    '# $   #',
    '#   # #',
    '#######'
  ] }
];

export function sokobanStars(level: number, moves: number, pushes: number): number {
  if (level < 1 || level > SOKOBAN_LEVELS.length) { return 0; }
  const spec: SokobanLevel = SOKOBAN_LEVELS[level - 1];
  const threeMoveLimit: number = Math.max(spec.minMoves + 4, Math.ceil(spec.minMoves * 1.15));
  if (pushes <= spec.minPushes && moves <= threeMoveLimit) { return 3; }
  if (pushes <= Math.ceil(spec.minPushes * 1.35) || moves <= Math.ceil(spec.minMoves * 1.5)) { return 2; }
  return 1;
}
