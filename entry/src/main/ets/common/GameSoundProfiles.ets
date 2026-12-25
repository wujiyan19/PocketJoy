/** Deterministic sound family mapping and per-game pitch offset (matches generate-game-sounds.cjs). */
const SOUND_FAMILIES: string[] = [
  'wood', 'tile', 'pop', 'paper', 'water', 'jump', 'hit', 'laser', 'bell'
];

const SOUND_FAMILY_MEMBERS: string[] = [
  'hanoi peg xiangqi chess klotski',
  '2048 tetris minesweeper slidepuzzle blockfit tilestack screwout parkingjam sokoban picturepuzzle',
  'snake match3 bubbleshooter fruitmerge linktiles mahjongsolitaire groupclear buscolor arrowclear blackhole fisheat',
  'memorycard solitaire spider freecell',
  'watersort fishing',
  'runner platformer grapple flappy rollingball hillclimb drift',
  'whackmole brickbreaker fruitslice pingpong airhockey',
  'shooter tanks survival',
  'sudoku guessnumber lights flood maze nonogram arithmetic compare sequence binary targetsum schulte memorysequence reaction rhythm untangle beatjump melody'
];

const GAME_TO_FAMILY: Map<string, string> = buildFamilyMap();

function buildFamilyMap(): Map<string, string> {
  const map: Map<string, string> = new Map<string, string>();
  for (let i: number = 0; i < SOUND_FAMILIES.length; i++) {
    const members: string[] = SOUND_FAMILY_MEMBERS[i].split(' ');
    for (let j: number = 0; j < members.length; j++) {
      map.set(members[j], SOUND_FAMILIES[i]);
    }
  }
  return map;
}

export function soundFamilyForGame(gameId: string): string {
  return GAME_TO_FAMILY.get(gameId) ?? 'bell';
}

function fnv1a(text: string): number {
  let value: number = 2166136261;
  for (let i: number = 0; i < text.length; i++) {
    value = Math.imul(value ^ text.charCodeAt(i), 16777619);
  }
  return value >>> 0;
}

export function soundPitchForGame(gameId: string): number {
  const raw: number = 0.9 + (fnv1a(gameId) >>> 0) / 4294967296 * 0.2;
  return Math.round(raw * 1000) / 1000;
}
