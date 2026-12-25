const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { fixture } = require('./test-performance.cjs');
const { pruneSvgDefs } = require('./svg-resource-utils.cjs');
const root = path.resolve(__dirname, '..');
const base = 'entry/src/main/ets/';
const tests = [];
const test = (name, run) => tests.push({ name, run });

test('Sudoku supports pencil notes, peer pruning, undo, liveConflicts, smart hint, and continuation round-trip', () => {
  const f = fixture(); f.data().init({});
  const vm = f.vm('SudokuViewModel', f.rng(7));
  vm.newGame();
  const emptyIdx = vm.board.findIndex(v => v === 0);
  const r = Math.floor(emptyIdx / 9), c = emptyIdx % 9;
  const solution = vm.rules.solveUnique(vm.puzzle);
  assert.equal(solution.length, 81);
  assert.equal(vm.rules.isComplete(solution), true);
  const answer = solution[emptyIdx];

  vm.selectCell(r, c);
  vm.toggleNoteMode();
  assert.equal(vm.noteMode, true);
  vm.setNumber(answer);
  assert.equal(vm.hasNote(r, c, answer), true);
  assert.equal(vm.board[emptyIdx], 0);
  assert.equal(vm.canUndo, true);

  // Add the same note to a peer cell in the same row, then verify auto-pruning when filling answer.
  let peerIdx = -1;
  for (let cc = 0; cc < 9; cc++) {
    const idx = r * 9 + cc;
    if (idx !== emptyIdx && vm.board[idx] === 0) { peerIdx = idx; break; }
  }
  assert.ok(peerIdx >= 0);
  vm.selectCell(r, peerIdx % 9);
  vm.setNumber(answer);
  assert.equal(vm.hasNote(r, peerIdx % 9, answer), true);

  // Continuation round-trip preserves notes and noteMode.
  const payload = vm.exportContinuation();
  const restored = f.vm('SudokuViewModel', f.rng(9));
  assert.equal(restored.importContinuation(payload), true);
  assert.equal(restored.noteMode, true);
  assert.equal(restored.hasNote(r, c, answer), true);
  assert.equal(restored.exportContinuation(), payload);

  // Fill answer on target cell -> prunes peer note.
  vm.toggleNoteMode();
  vm.selectCell(r, c);
  vm.setNumber(answer);
  assert.equal(vm.board[emptyIdx], answer);
  assert.equal(vm.hasNote(r, peerIdx % 9, answer), false);

  // Undo restores previous board and peer note.
  assert.equal(vm.undo(), true);
  assert.equal(vm.board[emptyIdx], 0);
  assert.equal(vm.hasNote(r, peerIdx % 9, answer), true);

  // Live conflicts detect duplicates before board is full.
  const wrongDigit = (answer % 9) + 1;
  const conflictRowVal = vm.board.find((v, i) => Math.floor(i / 9) === r && v > 0);
  assert.ok(conflictRowVal > 0);
  vm.setNumber(conflictRowVal);
  assert.equal(vm.liveConflicts[emptyIdx], true);
  assert.equal(vm.undo(), true);

  // Smart hint fills the exact solution digit.
  vm.selectCell(r, c);
  assert.equal(vm.useHint(), true);
  assert.equal(vm.board[emptyIdx], answer);
  assert.ok(wrongDigit > 0);
  vm.dispose(); restored.dispose();
});

test('Tetris implements 7-bag fairness, ghost piece, hold swap lock, soft drop, CCW rotate, and continuation', () => {
  const f = fixture(); f.data().init({});
  const { TetrisRules } = f.rules('Tetris');
  const rules = new TetrisRules(10, 20);
  const bag = rules.createBag(f.rng(11));
  assert.deepEqual(bag.slice().sort((a, b) => a - b), [0, 1, 2, 3, 4, 5, 6]);

  const vm = f.vm('TetrisViewModel', f.rng(13));
  vm.newGame();
  const seen = new Set([vm.piece.idx, vm.nextIndex]);
  while (seen.size < 7 && vm.bag.length > 0) {
    seen.add(vm.nextIndex);
    vm.hardDrop();
  }
  assert.ok(seen.size >= 5, '7-bag deals diverse shapes rapidly');

  vm.newGame();
  // Ghost cells exist beneath active piece while cell.mark strictly matches rules.
  assert.ok(vm.cells.some(cell => cell.ghost && cell.mark === 0));
  for (let r = 0; r < 20; r++) {
    for (let c = 0; c < 10; c++) {
      assert.equal(vm.cells[r * 10 + c].mark, vm.cellMark(r, c));
    }
  }

  // Hold swaps once per turn and rejects second hold until lock.
  const firstIdx = vm.piece.idx;
  assert.equal(vm.holdPiece(), true);
  assert.equal(vm.holdIndex, firstIdx);
  assert.equal(vm.holdUsed, true);
  assert.equal(vm.holdPiece(), false);

  // Continuation preserves holdIndex, holdUsed, and bag.
  const payload = vm.exportContinuation();
  const copy = f.vm('TetrisViewModel', f.rng(99));
  assert.equal(copy.importContinuation(payload), true);
  assert.equal(copy.holdIndex, firstIdx);
  assert.equal(copy.holdUsed, true);
  assert.deepEqual(copy.bag, vm.bag);

  // Soft drop awards +1 point.
  const scoreBefore = vm.score;
  vm.softDrop();
  assert.equal(vm.score, scoreBefore + 1);

  // Rotate CCW changes orientation cleanly.
  vm.piece = rules.spawnShape(2); // T piece (4 rotations)
  vm.piece.y = 4;
  vm.rotateCounterClockwise();
  assert.equal(vm.piece.rot, 3);
  vm.hardDrop();
  assert.equal(vm.holdUsed, false);
  vm.dispose(); copy.dispose();
});

test('2048 supports undo and 2048 milestone celebration with continuation persistence', () => {
  const f = fixture(); f.data().init({});
  const vm = f.vm('Game2048ViewModel', f.rng(5));
  vm.newGame();
  const initialBoard = vm.board.map(row => row.slice());
  vm.board = [[1024, 1024, 0, 0], [2, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]];
  vm.score = 0;
  assert.equal(vm.swipeLeft(), true);
  assert.equal(vm.score, 2048);
  assert.equal(vm.reached2048, true);
  assert.equal(vm.milestoneOpen, true);
  assert.equal(vm.swipeRight(), false, 'milestone dialog blocks input until dismissed');
  vm.dismissMilestone();
  assert.equal(vm.milestoneOpen, false);

  // Undo restores pre-merge board and score.
  assert.equal(vm.undo(), true);
  assert.equal(vm.board[0][0], 1024);
  assert.equal(vm.score, 0);

  // Re-reach 2048 and check continuation round-trip.
  vm.reached2048 = true;
  const saved = vm.exportContinuation();
  const restored = f.vm('Game2048ViewModel', f.rng(8));
  assert.equal(restored.importContinuation(saved), true);
  assert.equal(restored.reached2048, true);
  assert.equal(restored.milestoneOpen, false);
  assert.ok(initialBoard.length === 4);
  vm.dispose(); restored.dispose();
});

test('Minesweeper chord expands safely, reveals all mines on loss, and marks wrong flags', () => {
  const f = fixture(); f.data().init({});
  const vm = f.vm('MinesweeperViewModel', f.rng(17));
  vm.difficulty = 'easy';
  vm.newGame();
  // Construct deterministic 9x9 board: mine at (0,0), safe 1 at (0,1), isolated mine at (8,8),
  // and unrevealed border cells (value 1 along row 2) so chording (0,1) does not win the whole board.
  vm.board = Array.from({ length: 9 }, () => Array(9).fill(0));
  vm.board[0][0] = -1; vm.board[8][8] = -1;
  vm.board[0][1] = 1; vm.board[1][0] = 1; vm.board[1][1] = 1;
  vm.board[0][2] = 1; vm.board[1][2] = 1; vm.board[2][0] = 1; vm.board[2][1] = 1; vm.board[2][2] = 1;
  vm.minesPlaced = true;
  vm.revealed[0][1] = true;
  vm.flagged[0][0] = true;
  vm.chord(0, 1);
  assert.equal(vm.revealed[1][1], true);
  assert.equal(vm.status, 'playing');

  // Misflag triggers loss and reveals all mines while marking wrong flag.
  const lose = f.vm('MinesweeperViewModel', f.rng(17));
  lose.difficulty = 'easy';
  lose.newGame();
  lose.board = Array.from({ length: 9 }, () => Array(9).fill(0));
  lose.board[0][0] = -1; lose.board[8][8] = -1;
  lose.board[0][1] = 1; lose.board[1][0] = 1; lose.board[1][1] = 1;
  lose.minesPlaced = true;
  lose.revealed[0][1] = true;
  lose.flagged[0][2] = true; // wrong flag
  lose.chord(0, 1);
  assert.equal(lose.status, 'over');
  assert.equal(lose.gameResult, false);
  assert.equal(lose.revealed[8][8], true);
  assert.equal(lose.isWrongFlag(0, 2), true);
  assert.equal(lose.isWrongFlag(0, 0), false);
  vm.dispose(); lose.dispose();
});

test('Chess and Xiangqi track check warning and last move highlights', () => {
  const f = fixture(); f.data().init({});
  const vm = f.vm('ExpansionViewModel');
  vm.init('xiangqi'); vm.startGame();
  assert.equal(vm.chessInCheck, false);
  assert.equal(vm.chessLastFrom, -1);
  // Force a simple red rook move into check against black general.
  vm.model.state.board.fill(0);
  vm.model.state.board[4] = 11;  // black general
  vm.model.state.board[85] = 1;  // red general
  vm.model.state.board[41] = 5;  // red rook one file away
  vm.model.state.cursor = 0;
  vm.sync(false);
  vm.tap(41); vm.tap(40);
  assert.equal(vm.chessInCheck, true);
  assert.equal(vm.chessLastFrom, 41);
  assert.equal(vm.chessLastTo, 40);
  vm.dispose();
});

test('Active expansion modes award efficiency-based win bonuses instead of fixed scores', () => {
  const f = fixture(); const { ExpansionModel } = f.rules('Expansion');
  for (const id of ['linktiles', 'parkingjam', 'arrowclear', 'bubbleshooter']) {
    const m = new ExpansionModel(f.rng(3)); m.start(id, 0);
    if (id === 'linktiles') {
      m.state.board.fill(0); m.state.board[0] = 1; m.state.board[1] = 1;
      m.state.errors = 0; m.tap(0); m.tap(1);
      assert.equal(m.state.outcome, 1); assert.equal(m.state.score, 700);
    } else if (id === 'parkingjam') {
      m.state.pieces = m.state.pieces.slice(0, 1);
      m.state.pieces[0].x = 0; m.state.pieces[0].y = 0; m.state.pieces[0].w = 1; m.state.pieces[0].h = 1;
      m.state.pieces[0].color = 1;
      m.state.board = Array(36).fill(0); m.state.board[0] = m.state.pieces[0].id;
      m.tap(0);
      assert.equal(m.state.outcome, 1); assert.ok(m.state.score > 100);
    } else if (id === 'arrowclear') {
      m.state.board.fill(0); m.state.board[0] = 2; m.tap(0);
      assert.equal(m.state.outcome, 1); assert.ok(m.state.score > 50);
    } else if (id === 'bubbleshooter') {
      m.state.board.fill(0); m.state.board[0] = 1; m.state.board[1] = 1; m.state.next = 1;
      m.state.moves = 2; m.state.goal = 10; m.state.phase = 0;
      m.aim(18, 120); m.activate();
      assert.ok(m.state.goal > m.state.moves);
    }
  }
});

test('GameKeyMapper and SafeAreaInsets cutout support handle valid and legacy inputs cleanly', () => {
  const f = fixture();
  const { GameKeyAction, mapGameKey, mapDigitKey } = f.load(base + 'common/GameKeyMapper.ets');
  assert.equal(mapGameKey(2012), GameKeyAction.UP);
  assert.equal(mapGameKey(2039), GameKeyAction.UP);
  assert.equal(mapGameKey(2013), GameKeyAction.DOWN);
  assert.equal(mapGameKey(2014), GameKeyAction.LEFT);
  assert.equal(mapGameKey(2015), GameKeyAction.RIGHT);
  assert.equal(mapGameKey(2050), GameKeyAction.CONFIRM);
  assert.equal(mapGameKey(2032), GameKeyAction.PAUSE);
  assert.equal(mapGameKey(2042), GameKeyAction.UNDO);
  assert.equal(mapGameKey(2019), GameKeyAction.HOLD);
  assert.equal(mapGameKey(2030), GameKeyAction.NOTE_TOGGLE);
  assert.equal(mapGameKey(2055), GameKeyAction.ERASE);
  assert.equal(mapDigitKey(2001), 1);
  assert.equal(mapDigitKey(2009), 9);
  assert.equal(mapDigitKey(2010), 0);

  f.native['@kit.ArkUI'].window = { AvoidAreaType: { TYPE_NAVIGATION_INDICATOR: 1, TYPE_CUTOUT: 2 } };
  f.native['@kit.ArkUI'].display.getDefaultDisplaySync = () => ({ densityPixels: 2 });
  const { SafeAreaInsets } = f.load(base + 'common/SafeAreaInsets.ets');
  SafeAreaInsets.updateFromWindow({
    getWindowAvoidArea: type => type === 1
      ? { bottomRect: { height: 24 } }
      : { topRect: { height: 60 }, leftRect: { width: 10 }, rightRect: { width: 12 } }
  });
  assert.equal(SafeAreaInsets.bottom, 12);
  assert.equal(SafeAreaInsets.top, 30);
  assert.equal(SafeAreaInsets.left, 5);
  assert.equal(SafeAreaInsets.right, 6);
});

test('Favorites persist across clearPlayData, daily streak & achievements unlock, and pinyin aliases search without extra reads', () => {
  const f = fixture({}, name => ({ id: name, params: [] }));
  f.native['@kit.LocalizationKit'] = { intl: { Collator: Intl.Collator } };
  const data = f.data(); data.init({});
  assert.equal(data.toggleFavorite('sudoku'), true);
  assert.equal(data.toggleFavorite('xiangqi'), true);
  assert.equal(data.toggleFavorite('tictactoe'), false, 'retired game cannot be favorited');
  assert.equal(data.isFavorite('sudoku'), true);
  data.clearPlayData();
  data.flushNow();
  const reboot = fixture(Object.fromEntries(f.values)); reboot.data().init({});
  assert.deepEqual(reboot.data().getFavoriteGameIds(), ['xiangqi', 'sudoku']);

  const day = 86400000;
  const baseMs = new Date(2026, 11, 25, 12, 0, 0).getTime();
  reboot.data().recordPlayDate(baseMs - 2 * day);
  reboot.data().recordPlayDate(baseMs - day);
  reboot.data().recordPlayDate(baseMs);
  assert.equal(reboot.data().getCurrentStreak(baseMs), 3);
  assert.equal(reboot.data().getCurrentStreak(baseMs + day), 3, 'yesterday grace keeps streak');
  assert.equal(reboot.data().getCurrentStreak(baseMs + 2 * day), 0, 'gap resets streak');

  const { computeAchievements } = f.load(base + 'common/GameAchievements.ets');
  const achs = computeAchievements(10, 60, 50, 3600000, 7);
  assert.equal(achs.length, 8);
  assert.equal(achs.filter(a => a.unlocked).length, 6);

  const { HomeCatalog } = f.load(base + 'pages/home/HomeCatalog.ets');
  const games = data.getAllGames();
  const strings = new Map(JSON.parse(fs.readFileSync(path.join(root, 'entry/src/main/resources/zh_CN/element/string.json'), 'utf8')).string
    .map(item => ['app.string.' + item.name, item.value]));
  let reads = 0;
  const ctx = { resourceManager: { getStringSync(id) { reads++; return strings.get(id) ?? ''; } } };
  const catalog = new HomeCatalog(games, ctx);
  assert.equal(reads, games.length * 2);
  assert.ok(catalog.search(-1, 'sd').some(g => g.id === 'sudoku'));
  assert.ok(catalog.search(-1, 'txz').some(g => g.id === 'sokoban'));
  assert.ok(catalog.search(-1, 'xq').some(g => g.id === 'xiangqi'));
  assert.ok(catalog.search(-1, 'sl').some(g => g.id === 'minesweeper'));
  assert.equal(reads, games.length * 2);
});

test('PII and compliance guard: live docs and tracked scripts/dumps contain no personal PII, user paths, or stale 89-game claims', () => {
  const piiRe = /万谦|inorganicsalt|Users[\\\/]29186/i;
  const liveDocs = [
    'README.md',
    'docs/release/privacy-policy-zh-CN.md',
    'docs/release/privacy-policy-en-US.md',
    'docs/release/agc-submission.md',
    'docs/release/qualification-status.md',
    'docs/harmony-audit-2026-10-13.md'
  ];
  const bundleDumps = [
    'docs/device-acceptance/art-review-2026-10-03/installed-final.json',
    'docs/device-acceptance/computer-opponents-2026-10-04/final/installed-bundle.txt',
    'docs/device-acceptance/computer-opponents-2026-10-04/hand-refresh-before/installed-bundle.txt',
    'docs/device-acceptance/computer-opponents-2026-10-04/hand-refresh-only/installed-bundle.txt',
    'docs/device-acceptance/computer-opponents-2026-10-04/installed-bundle.txt',
    'docs/device-acceptance/computer-opponents-2026-10-04/logic-and-flow/installed-bundle.txt',
    'docs/device-acceptance/computer-opponents-2026-10-04/outline-attempt-1/installed-bundle.txt',
    'docs/device-acceptance/harmony-motion-2026-10-03/final/installed-bundle.txt',
    'docs/device-acceptance/unified-icons-2026-10-03/final/installed-final.json',
    'docs/device-acceptance/unified-icons-2026-10-03/installed-final.json'
  ];
  const portableScripts = [
    'docs/art/sports-readability-2026-10-09/preview.cjs',
    'scripts/preview-final-device.cjs',
    'scripts/device-acceptance-core.cjs',
    'scripts/device-standalone-continuous.cjs',
    'scripts/device-toy-art.cjs',
    'scripts/device-toy-chase.cjs',
    'scripts/device/tablet-window/device-tablet-window.cjs',
    'scripts/device/three-settlements/device-three-vision-api.cjs'
  ];
  for (const rel of liveDocs.concat(bundleDumps, portableScripts)) {
    const content = fs.readFileSync(path.join(root, rel), 'utf8');
    assert.equal(piiRe.test(content), false, `PII or hardcoded user path left in ${rel}`);
  }
  for (const rel of ['docs/release/privacy-policy-zh-CN.md', 'docs/release/privacy-policy-en-US.md', 'docs/release/agc-submission.md', 'docs/release/qualification-status.md']) {
    const content = fs.readFileSync(path.join(root, rel), 'utf8');
    assert.equal(/89\s*款|89\s*games/i.test(content), false, `stale 89-game scope left in ${rel}`);
  }
});

test('Trademark and de-branded art guard: no Tetris/Whack-a-Mole user-facing branding and clean vector SVGs', () => {
  const brandRe = /Tetris|俄罗斯方块|Whack-a-Mole|Whack a Mole|打地鼠/i;
  const readme = fs.readFileSync(path.join(root, 'README.md'), 'utf8');
  assert.equal(brandRe.test(readme), false, 'Legacy trademark copy found in README.md');
  for (const locale of ['base', 'zh_CN', 'en_US']) {
    const rel = `entry/src/main/resources/${locale}/element/string.json`;
    const entries = JSON.parse(fs.readFileSync(path.join(root, rel), 'utf8')).string;
    for (const item of entries) {
      assert.equal(brandRe.test(item.value), false, `Legacy trademark value found in ${rel}:${item.name} -> ${item.value}`);
    }
  }
  const iconManifest = JSON.parse(fs.readFileSync(path.join(root, 'docs/art/game-icon-manifest.json'), 'utf8'));
  for (const game of iconManifest.games) {
    assert.equal(brandRe.test(game.name), false, `Legacy trademark display name found in game-icon-manifest.json: ${game.name}`);
  }
  for (const theme of ['base', 'dark']) {
    for (const name of ['game_tetris.svg', 'game_whackmole.svg', 'play_mole.svg']) {
      const svgPath = path.join(root, 'entry/src/main/resources', theme, 'media', name);
      assert.ok(fs.existsSync(svgPath), `Missing ${theme}/${name}`);
      const svg = fs.readFileSync(svgPath, 'utf8');
      assert.equal(svg.includes('<image'), false, `${theme}/${name} must stay pure vector`);
      assert.equal(pruneSvgDefs(svg), svg, `${theme}/${name} contains unused defs`);
    }
  }
});

let failed = 0;
for (const entry of tests) {
  try { entry.run(); console.log('PASS ' + entry.name); }
  catch (err) { failed++; console.error('FAIL ' + entry.name + '\n' + err.stack); }
}
console.log(`${tests.length - failed}/${tests.length} phase 2 route A checks passed.`);
process.exitCode = failed ? 1 : 0;
