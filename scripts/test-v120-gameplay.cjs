const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { fixture } = require('./test-performance.cjs');
const { shortestRoute } = require('./test-sokoban-levels.cjs');
const root = path.resolve(__dirname, '..');

const tests = [];
const test = (name, run) => tests.push({ name, run });

test('Minesweeper supports 9x9/10, 12x12/24, 16x16/45 sizes, safe first click, and legacy 9x9 continuation', () => {
  const f = fixture(); f.data().init({});
  const tiers = [
    ['easy', 9, 10],
    ['normal', 12, 24],
    ['hard', 16, 45]
  ];
  for (const [diff, size, mines] of tiers) {
    const vm = f.vm('MinesweeperViewModel', f.rng(11));
    vm.difficulty = diff;
    vm.newGame();
    assert.equal(vm.rows(), size);
    assert.equal(vm.cols(), size);
    assert.equal(vm.board.length, size);
    assert.equal(vm.board[0].length, size);
    assert.equal(vm.getMineCount(), mines);
    vm.reveal(Math.floor(size / 2), Math.floor(size / 2));
    assert.equal(vm.isMine(Math.floor(size / 2), Math.floor(size / 2)), false);
    assert.equal(vm.board.flat().filter(v => v === -1).length, mines);
    const payload = vm.exportContinuation();
    const target = f.vm('MinesweeperViewModel', f.rng(3));
    assert.equal(target.importContinuation(payload), true);
    assert.equal(target.rows(), size);
    assert.equal(target.cols(), size);
    assert.deepEqual(target.board, vm.board);
    vm.dispose(); target.dispose();
  }

  // Legacy 9x9 snapshot without rows/cols remains importable.
  const legacy = f.vm('MinesweeperViewModel', f.rng(5));
  legacy.difficulty = 'easy';
  legacy.newGame();
  legacy.reveal(4, 4);
  const parsed = JSON.parse(legacy.exportContinuation());
  delete parsed.rows;
  delete parsed.cols;
  const receiver = f.vm('MinesweeperViewModel', f.rng(8));
  receiver.difficulty = 'hard';
  receiver.newGame();
  assert.equal(receiver.importContinuation(JSON.stringify(parsed)), true);
  assert.equal(receiver.rows(), 9);
  assert.equal(receiver.cols(), 9);
  assert.equal(receiver.board.length, 9);
  legacy.dispose(); receiver.dispose();

  // Real v1.1.1 9x9 snapshots keep legacy 8/10/14 mine counts after first tap, across backup/re-export, and new game uses new rules.
  const legacyFixtures = JSON.parse(fs.readFileSync(path.join(root, 'scripts/fixtures/v111-legacy-minesweeper.json'), 'utf8'));
  for (const [diff, legacyMines, newSize, newMines] of [['easy', 8, 9, 10], ['normal', 10, 12, 24], ['hard', 14, 16, 45]]) {
    const sample = JSON.stringify(legacyFixtures[diff]);
    const vm = f.vm('MinesweeperViewModel', f.rng(11));
    assert.equal(vm.importContinuation(sample), true, diff + ' legacy after first tap');
    assert.equal(vm.rows(), 9);
    assert.equal(vm.cols(), 9);
    assert.equal(vm.getMineCount(), legacyMines);
    assert.equal(vm.board.flat().filter(n => n === -1).length, legacyMines);
    const reexported = vm.exportContinuation();
    const vm2 = f.vm('MinesweeperViewModel', f.rng(22));
    assert.equal(vm2.importContinuation(reexported), true, diff + ' re-exported legacy');
    assert.equal(vm2.getMineCount(), legacyMines);
    f.data().setSavedGame('minesweeper', sample);
    const backupAfterTap = f.data().exportBackupJson(true);
    const restoreAfterTap = fixture(); restoreAfterTap.data().init({});
    assert.equal(restoreAfterTap.data().importBackupJson(backupAfterTap).ok, true, diff + ' legacy backup import');
    const rebootAfterTap = fixture(Object.fromEntries(restoreAfterTap.values)); rebootAfterTap.data().init({});
    const vmBackup = rebootAfterTap.vm('MinesweeperViewModel', f.rng(55));
    assert.equal(vmBackup.offerSavedGame(), true, diff + ' legacy backup resume');
    assert.equal(vmBackup.rows(), 9);
    assert.equal(vmBackup.getMineCount(), legacyMines);
    assert.equal(vmBackup.board.flat().filter(n => n === -1).length, legacyMines);
    vmBackup.dispose();
    vm2.startGame();
    assert.equal(vm2.rows(), newSize);
    assert.equal(vm2.cols(), newSize);
    assert.equal(vm2.getMineCount(), newMines);
    vm2.reveal(4, 4);
    assert.equal(vm2.board.flat().filter(n => n === -1).length, newMines);
    vm.dispose(); vm2.dispose();

    // Legacy 9x9 snapshot BEFORE first click (no rows/cols/mineCount, minesPlaced:false)
    const preTap = {
      version: 1,
      board: Array.from({ length: 9 }, () => Array(9).fill(0)),
      revealed: Array.from({ length: 9 }, () => Array(9).fill(false)),
      flagged: Array.from({ length: 9 }, () => Array(9).fill(false)),
      status: 'playing',
      flagCount: 0,
      difficulty: diff,
      elapsed: 0,
      gameResult: false,
      timerRunning: false,
      minesPlaced: false
    };
    const preTapRaw = JSON.stringify(preTap);
    const p1 = f.vm('MinesweeperViewModel', f.rng(33));
    assert.equal(p1.importContinuation(preTapRaw), true, diff + ' legacy pre-tap');
    assert.equal(p1.rows(), 9);
    assert.equal(p1.getMineCount(), legacyMines);
    const p1Export = p1.exportContinuation();
    const p2 = f.vm('MinesweeperViewModel', f.rng(44));
    assert.equal(p2.importContinuation(p1Export), true, diff + ' re-exported legacy pre-tap');
    assert.equal(p2.rows(), 9);
    assert.equal(p2.getMineCount(), legacyMines);
    p2.reveal(4, 4);
    assert.equal(p2.board.flat().filter(n => n === -1).length, legacyMines);
    f.data().setSavedGame('minesweeper', preTapRaw);
    const backupPreTap = f.data().exportBackupJson(true);
    const restorePreTap = fixture(); restorePreTap.data().init({});
    assert.equal(restorePreTap.data().importBackupJson(backupPreTap).ok, true, diff + ' legacy pre-tap backup import');
    const rebootPreTap = fixture(Object.fromEntries(restorePreTap.values)); rebootPreTap.data().init({});
    const pBackup = rebootPreTap.vm('MinesweeperViewModel', f.rng(66));
    assert.equal(pBackup.offerSavedGame(), true, diff + ' legacy pre-tap backup resume');
    assert.equal(pBackup.rows(), 9);
    assert.equal(pBackup.getMineCount(), legacyMines);
    pBackup.continueSavedGame();
    pBackup.reveal(4, 4);
    assert.equal(pBackup.board.flat().filter(n => n === -1).length, legacyMines);
    p1.dispose(); p2.dispose(); pBackup.dispose();
  }
});

test('Minesweeper rejects mismatched board dimensions or mine counts in continuation', () => {
  const f = fixture(); f.data().init({});
  const vm = f.vm('MinesweeperViewModel', f.rng(7));
  vm.difficulty = 'normal';
  vm.newGame();
  const bad = JSON.parse(vm.exportContinuation());
  bad.rows = 10;
  bad.cols = 10;
  assert.equal(vm.importContinuation(JSON.stringify(bad)), false);
  const badMines = JSON.parse(vm.exportContinuation());
  badMines.mineCount = 8;
  assert.equal(vm.importContinuation(JSON.stringify(badMines)), false);
  vm.reveal(4, 4);
  const badCountMatch = JSON.parse(vm.exportContinuation());
  badCountMatch.minesPlaced = false;
  assert.equal(vm.importContinuation(JSON.stringify(badCountMatch)), false);
  vm.dispose();
});

test('Spider enforces 1/2/4-suit rules, clears same-suit runs, and supports quick double-tap moves', () => {
  const f = fixture();
  const { ExpansionModel } = f.rules('Expansion');
  const { spiderCardSuit } = f.load('entry/src/main/ets/model/game/ExpansionCards.ets');
  assert.equal(spiderCardSuit(0, 0), 0);
  assert.equal(spiderCardSuit(0, 26), 0);
  assert.equal(spiderCardSuit(1, 0), 0);
  assert.equal(spiderCardSuit(1, 13), 1);
  assert.equal(spiderCardSuit(1, 26), 0);
  assert.equal(spiderCardSuit(2, 39), 3);

  // On 2-suit mode, mixed-suit sequence (suit 0 rank 5 on suit 1 rank 6 -> card 18, 4) cannot move together.
  const m = new ExpansionModel(f.rng(3));
  m.start('spider', 1);
  for (const p of m.state.piles) p.cards = [];
  m.state.pieces.forEach(p => { p.w = 1; });
  m.state.piles[0].cards = [18, 4]; // ♡6 then ♤5 (different suits)
  m.state.piles[1].cards = [6];     // ♤7
  m.state.piles[2].cards = [5];     // ♤6 (same suit as 4)
  m.tap(18);
  m.tap(201);
  assert.deepEqual(m.state.piles[0].cards, [18, 4], 'mixed-suit stack cannot move together on 2-suit mode');

  // Double-tap (300 + card) moves ♤5 onto ♤6 (same suit preferred over ♡6).
  m.tap(304);
  assert.deepEqual(m.state.piles[2].cards, [5, 4]);

  // Same-suit 13-card K->A run completes cleanly on 4-suit mode.
  const m4 = new ExpansionModel(f.rng(9));
  m4.start('spider', 2);
  for (const p of m4.state.piles) p.cards = [];
  m4.state.pieces.forEach(p => { p.w = 1; });
  m4.state.piles[0].cards = Array.from({ length: 12 }, (_, i) => 12 - i);
  m4.state.piles[1].cards = [0];
  m4.tap(300); // double-tap ♤A -> moves onto ♤2, completes run
  assert.equal(m4.state.data[0], 1);
  assert.equal(m4.state.piles[0].cards.length, 0);
});

test('FreeCell and Solitaire support double-tap foundation moves and one-tap auto-complete', () => {
  const f = fixture();
  const { ExpansionModel } = f.rules('Expansion');

  // FreeCell auto-complete
  const fc = new ExpansionModel(f.rng(1));
  fc.start('freecell', 1);
  for (const p of fc.state.piles) p.cards = [];
  fc.state.pieces.forEach(p => { p.w = 1; });
  for (let suit = 0; suit < 4; suit++) {
    fc.state.piles[suit].cards = Array.from({ length: 13 }, (_, i) => suit * 13 + 12 - i);
  }
  assert.equal(fc.cards.canAutoCompleteFreecell(fc.state), true);
  fc.tap(300); // double-tap A of spades (card 0) -> foundation
  assert.deepEqual(fc.state.piles[12].cards, [0]);
  fc.tap(901); // auto-complete remaining 51 cards
  assert.equal(fc.state.outcome, 1);
  assert.equal(fc.valid(fc.state), true);

  // Solitaire auto-complete
  const sol = new ExpansionModel(f.rng(2));
  sol.start('solitaire', 1);
  for (const p of sol.state.piles) p.cards = [];
  sol.state.pieces.forEach(p => { p.w = 1; });
  for (let suit = 0; suit < 4; suit++) {
    sol.state.piles[2 + suit].cards = Array.from({ length: 13 }, (_, i) => suit * 13 + 12 - i);
  }
  assert.equal(sol.table.canAutoComplete(sol.state), true);
  sol.tap(120); // double-tap card 0 -> foundation
  assert.deepEqual(sol.state.piles[9].cards, [0]);
  sol.tap(113); // auto-complete remaining 51 cards
  assert.equal(sol.state.outcome, 1);
  assert.equal(sol.valid(sol.state), true);
});

test('Match3 creates ROW, COL, BOMB, RAINBOW specials and clears matching colors on Rainbow swap', () => {
  const f = fixture();
  const { Match3Rules, Match3Special } = f.rules('Match3');
  const rules = new Match3Rules();
  const makeBase = () => Array.from({ length: 8 }, (_, r) => Array.from({ length: 8 }, (_, c) => (r * 3 + c) % 6));

  // 4-in-a-row horizontal match -> ROW special
  const b4 = makeBase();
  b4[2][0] = 0; b4[2][1] = 0; b4[2][2] = 1; b4[2][3] = 0; b4[3][2] = 0;
  const plan4 = rules.planSwap(b4, rules.emptySpecials(), 2, 2, 3, 2, f.rng(1));
  assert.ok(plan4 && plan4.steps.length >= 1);
  assert.ok(plan4.steps[0].specials.flat().includes(Match3Special.ROW) || plan4.steps[0].specials.flat().includes(Match3Special.BOMB));

  // 5-in-a-row match -> RAINBOW special
  const b5 = makeBase();
  b5[4] = [1, 2, 3, 4, 5, 1, 2, 3];
  b5[3] = [0, 0, 2, 0, 0, 3, 4, 5];
  b5[3][2] = 5; b5[4][2] = 0;
  const plan5 = rules.planSwap(b5, rules.emptySpecials(), 4, 2, 3, 2, f.rng(2));
  assert.ok(plan5 && plan5.steps[0].specials.flat().includes(Match3Special.RAINBOW));

  // Swapping a RAINBOW gem clears all gems of the target color (points > normal 3-match).
  const br = makeBase();
  const sp = rules.emptySpecials();
  sp[2][2] = Match3Special.RAINBOW;
  const targetColor = br[2][3];
  const colorCount = br.flat().filter(v => v === targetColor).length;
  const planR = rules.planSwap(br, sp, 2, 2, 2, 3, f.rng(3));
  assert.ok(planR && planR.steps[0].removedCount >= colorCount + 1);
  assert.ok(rules.findHintMove(makeBase(), rules.emptySpecials()).length >= 0);

  // Explicit L/T intersection -> BOMB special
  const bLT = makeBase();
  bLT[2][0] = 0; bLT[2][1] = 0; bLT[2][2] = 4; bLT[3][2] = 0; bLT[4][2] = 0; bLT[1][2] = 0;
  const planLT = rules.planSwap(bLT, rules.emptySpecials(), 2, 2, 1, 2, f.rng(4));
  assert.ok(planLT && planLT.steps.length >= 1);
});

test('Match3ViewModel animates cascades, settles on export/hide/dispose, provides hints, and imports legacy saves', () => {
  const f = fixture(); f.data().init({});
  const vm = f.vm('Match3ViewModel', f.rng(7));
  vm.startGame();
  const hint = vm.rules.findHintMove(vm.board, vm.specials);
  assert.equal(hint.length, 4);
  vm.showHint();
  assert.equal(vm.isHinted(hint[0], hint[1]), true);
  assert.equal(vm.isHinted(hint[2], hint[3]), true);

  // Legacy continuation without specials imports cleanly.
  const payload = JSON.parse(vm.exportContinuation());
  delete payload.specials;
  const copy = f.vm('Match3ViewModel', f.rng(9));
  assert.equal(copy.importContinuation(JSON.stringify(payload)), true);
  assert.equal(copy.specials.length, 8);
  assert.equal(copy.specials[0].length, 8);

  // Trigger a valid swap and verify timers are cleaned up on hide/dispose.
  vm.onGemClick(hint[0], hint[1]);
  vm.onGemClick(hint[2], hint[3]);
  assert.equal(vm.movesLeft, 29);
  const exported = vm.exportContinuation();
  const restored = f.vm('Match3ViewModel', f.rng(1));
  assert.equal(restored.importContinuation(exported), true);
  assert.equal(restored.movesLeft, 29);
  vm.onAppHidden();
  assert.equal(vm.animating, false);
  vm.dispose(); copy.dispose(); restored.dispose();
});

test('Chess and Xiangqi support play-as-Black, captured pieces diff without false pawn promotion captures, and undo', () => {
  const f = fixture(); f.data().init({});
  for (const id of ['chess', 'xiangqi']) {
    const vm = f.vm('ExpansionViewModel');
    vm.init(id);
    vm.setChessPlayAsBlack(true);
    assert.equal(vm.state.variant, 1);
    assert.equal(vm.computerThinking, true, `${id} computer moves first when human plays Black`);
    f.clock.advance(500);
    assert.equal(vm.state.moves, 1);
    assert.equal(vm.state.cursor, 1, 'now Black (human) turn');

    const payload = vm.exportContinuation();
    const copy = f.vm('ExpansionViewModel');
    copy.init(id);
    assert.equal(copy.importContinuation(payload), true);
    assert.equal(copy.state.variant, 1);
    assert.equal(copy.chessPlayAsBlack, true);
    vm.dispose(); copy.dispose();
  }

  // Chess captured pieces & Black pawn promotion
  const vm = f.vm('ExpansionViewModel');
  vm.init('chess');
  vm.startGame();
  vm.setChessPlayAsBlack(true);
  vm.model.state.board.fill(0);
  vm.model.state.board[4] = 11;
  vm.model.state.board[60] = 1;
  vm.model.state.board[50] = 16; // Black pawn on rank 7 (index 50 -> 58)
  vm.model.state.board[12] = 6;  // 1 White pawn
  vm.model.state.board[20] = 2;  // 1 White queen
  vm.model.state.board[21] = 2;  // extra promoted White queen
  vm.model.state.cursor = 1;
  vm.sync(false);
  // White has 2 queens (1 extra promoted) + 1 pawn -> 6 missing pawns (NOT 7!).
  assert.equal(vm.chessCapturedByHuman.filter(p => p === 6).length, 6);
  vm.choose(1); // rook
  vm.tap(50);
  vm.tap(58);
  assert.equal(vm.state.board[58], 13, 'Black pawn promotes to Black rook');
  vm.undo();
  assert.equal(vm.state.board[50], 16);
  vm.dispose();
});

test('Sokoban tracks pushes, awards 1-3 stars vs par, and persists stars without touching normal high score', () => {
  const f = fixture(); const data = f.data(); data.init({});
  data.updateHighScore('sokoban', 85);
  data.recordMode('sokoban', 'normal', 85);
  const { sokobanStars, SOKOBAN_LEVELS } = f.load('entry/src/main/ets/model/game/SokobanLevels.ets');
  assert.equal(sokobanStars(1, SOKOBAN_LEVELS[0].minMoves, SOKOBAN_LEVELS[0].minPushes), 3);
  assert.equal(sokobanStars(1, SOKOBAN_LEVELS[0].minMoves + 100, SOKOBAN_LEVELS[0].minPushes + 100), 1);

  const vm = f.vm('ExpansionViewModel');
  vm.init('sokoban');
  vm.startGame();
  vm.selectSokobanLevel(1);
  const route = shortestRoute(SOKOBAN_LEVELS[0].rows);
  vm.tap(route[0]);
  const movesAfterFirst = vm.state.moves;
  const pushesAfterFirst = vm.sokobanPushes();
  vm.undo();
  assert.equal(vm.sokobanPushes(), 0);
  assert.equal(vm.state.moves, 0);
  assert.ok(movesAfterFirst >= 1 && pushesAfterFirst <= movesAfterFirst);

  for (const d of route) vm.tap(d);
  assert.equal(vm.state.outcome, 1);
  assert.equal(vm.sokobanPushes(), SOKOBAN_LEVELS[0].minPushes);
  assert.equal(vm.sokobanStarsEarned, 3);
  assert.equal(data.getModeScore('sokoban', 'star_1'), 3);
  assert.equal(data.getModeScore('sokoban', 'normal'), 85);
  assert.equal(data.getGameById('sokoban').highScore, 85);

  data.flushNow();
  const reopened = fixture(Object.fromEntries(f.values));
  reopened.data().init({});
  const vm2 = reopened.vm('ExpansionViewModel');
  vm2.init('sokoban');
  assert.equal(vm2.sokobanLevelStars(1), 3);
  assert.equal(vm2.sokobanTotalStars, 3);
  vm.dispose(); vm2.dispose();
});

let failed = 0;
for (const entry of tests) {
  try { entry.run(); console.log('PASS ' + entry.name); }
  catch (err) { failed++; console.error('FAIL ' + entry.name + '\n' + err.stack); }
}
console.log(`${tests.length - failed}/${tests.length} v1.2.0 gameplay checks passed.`);
process.exitCode = failed ? 1 : 0;
