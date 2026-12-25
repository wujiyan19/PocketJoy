const assert = require('node:assert/strict');
const { fixture } = require('./test-performance.cjs');

const tests = [];
const test = (name, run) => tests.push({ name, run });

test('DailyChallenge rotates all 5 games deterministically, handles leap-year calendar, streaks, and medals', () => {
  const f = fixture();
  const dc = f.load('entry/src/main/ets/common/DailyChallenge.ets');
  assert.equal(dc.isValidDailyDateKey('2024-02-29'), true);
  assert.equal(dc.isValidDailyDateKey('2025-02-29'), false);
  assert.equal(dc.isValidDailyDateKey('bad-date'), false);

  const seenGames = new Set();
  for (let day = 1; day <= 30; day++) {
    const key = '2026-12-' + String(day).padStart(2, '0');
    const a = dc.dailyChallengeForDate(key);
    const b = dc.dailyChallengeForDate(key);
    assert.deepEqual(a, b, 'deterministic spec for same date');
    assert.ok(a.seed >= 1 && a.seed <= 2147483646);
    seenGames.add(a.gameId);
  }
  assert.equal(seenGames.size, 5);

  // Calendar leap year Feb 2024 has 29 day cells + leading blanks.
  const febCells = dc.dailyChallengeMonthCells(2024, 1, ['2024-02-10', '2024-02-29'], '2024-02-15');
  assert.equal(febCells.filter(c => c.day > 0).length, 29);
  assert.equal(febCells.find(c => c.day === 10).completed, true);
  assert.equal(febCells.find(c => c.day === 15).isToday, true);
  assert.equal(febCells.find(c => c.day === 20).isFuture, true);
  assert.equal(dc.dailyChallengeMonthCount(['2024-02-10', '2024-02-10', '2024-03-01'], 2024, 1), 1);

  // Streak & medals
  assert.equal(dc.dailyChallengeStreak(['2026-12-23', '2026-12-24', '2026-12-25'], '2026-12-25'), 3);
  assert.equal(dc.dailyChallengeStreak(['2026-12-23', '2026-12-24'], '2026-12-25'), 2, 'yesterday grace');
  assert.equal(dc.dailyChallengeStreak(['2026-12-22'], '2026-12-25'), 0);
  assert.equal(dc.dailyChallengeMonthlyMedal(6), 0);
  assert.equal(dc.dailyChallengeMonthlyMedal(7), 1);
  assert.equal(dc.dailyChallengeMonthlyMedal(15), 2);
  assert.equal(dc.dailyChallengeMonthlyMedal(25), 3);

  // Launch handoff
  const spec = dc.dailyChallengeForDate('2026-12-25');
  dc.dailyChallengeSession.prepare(spec);
  assert.equal(dc.dailyChallengeSession.take('other'), null);
  assert.deepEqual(dc.dailyChallengeSession.take(spec.gameId), spec);
  assert.equal(dc.dailyChallengeSession.take(spec.gameId), null);
});

test('DailyChallenge seeds all 5 games deterministically, preserves normal saves, and persists completion', () => {
  const f = fixture();
  const data = f.data();
  data.init({});
  const dc = f.load('entry/src/main/ets/common/DailyChallenge.ets');

  // 1. Sudoku: preserves normal save, deterministic board, completes daily
  const normalSudoku = f.vm('SudokuViewModel', f.rng(1));
  normalSudoku.newGame();
  const idx = normalSudoku.board.findIndex(v => v === 0);
  normalSudoku.selectCell(Math.floor(idx / 9), idx % 9);
  normalSudoku.setNumber(1);
  const savedSudokuBefore = data.getSavedGame('sudoku');
  assert.ok(savedSudokuBefore.length > 0);
  normalSudoku.dispose();

  const sudokuSpec = new dc.DailyChallengeSpec('2026-12-01', 'sudoku', 12345, 'normal', 0, 1);
  const sdA = f.vm('SudokuViewModel', f.rng(2));
  const sdB = f.vm('SudokuViewModel', f.rng(99));
  sdA.startDailyChallenge(sudokuSpec);
  sdB.startDailyChallenge(sudokuSpec);
  assert.deepEqual(sdA.board, sdB.board);
  assert.equal(data.getSavedGame('sudoku'), savedSudokuBefore, 'daily Sudoku must not overwrite normal save');
  const solution = sdA.rules.solveUnique(sdA.puzzle);
  for (let i = 0; i < 81; i++) {
    if (!sdA.isFixed(Math.floor(i / 9), i % 9)) {
      sdA.selectCell(Math.floor(i / 9), i % 9);
      sdA.setNumber(solution[i]);
    }
  }
  assert.equal(sdA.dailyChallengeCompleted, true);
  assert.equal(data.isDailyChallengeCompleted('2026-12-01'), true);
  assert.equal(data.getSavedGame('sudoku'), savedSudokuBefore);
  sdA.dispose(); sdB.dispose();

  // 2. Minesweeper
  const mineSpec = new dc.DailyChallengeSpec('2026-12-02', 'minesweeper', 22222, 'normal', 0, 2);
  const mA = f.vm('MinesweeperViewModel', f.rng(3));
  const mB = f.vm('MinesweeperViewModel', f.rng(77));
  mA.startDailyChallenge(mineSpec);
  mB.startDailyChallenge(mineSpec);
  mA.reveal(5, 5);
  mB.reveal(5, 5);
  assert.deepEqual(mA.board, mB.board);
  for (let r = 0; r < mA.rows(); r++) {
    for (let c = 0; c < mA.cols(); c++) {
      if (!mA.isMine(r, c) && !mA.isRevealed(r, c)) { mA.reveal(r, c); }
    }
  }
  assert.equal(data.isDailyChallengeCompleted('2026-12-02'), true);
  mA.dispose(); mB.dispose();

  // 3. 2048
  const g2048Spec = new dc.DailyChallengeSpec('2026-12-03', '2048', 33333, 'normal', 1024, 3);
  const gA = f.vm('Game2048ViewModel', f.rng(4));
  const gB = f.vm('Game2048ViewModel', f.rng(88));
  gA.startDailyChallenge(g2048Spec);
  gB.startDailyChallenge(g2048Spec);
  assert.deepEqual(gA.board, gB.board);
  gA.board = [[512, 512, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]];
  gA.score = 0;
  assert.equal(gA.swipeLeft(), true);
  assert.equal(gA.dailyChallengeCompleted, true);
  assert.equal(data.isDailyChallengeCompleted('2026-12-03'), true);
  gA.dispose(); gB.dispose();

  // 4. Match3
  const m3Spec = new dc.DailyChallengeSpec('2026-12-04', 'match3', 44444, 'normal', 1200, 4);
  const cA = f.vm('Match3ViewModel', f.rng(5));
  const cB = f.vm('Match3ViewModel', f.rng(66));
  cA.startDailyChallenge(m3Spec);
  cB.startDailyChallenge(m3Spec);
  assert.deepEqual(cA.board, cB.board);
  const hint = cA.rules.findHintMove(cA.board, cA.specials);
  cA.score = 1190;
  cA.onGemClick(hint[0], hint[1]);
  cA.onGemClick(hint[2], hint[3]);
  cA.onAppHidden();
  assert.equal(cA.dailyChallengeCompleted, true);
  assert.equal(data.isDailyChallengeCompleted('2026-12-04'), true);
  cA.dispose(); cB.dispose();

  // 5. Sokoban
  const sokoSpec = new dc.DailyChallengeSpec('2026-12-05', 'sokoban', 55555, 'normal', 0, 5);
  const sA = f.vm('ExpansionViewModel');
  const sB = f.vm('ExpansionViewModel');
  sA.startDailyChallenge(sokoSpec);
  sB.startDailyChallenge(sokoSpec);
  assert.deepEqual(sA.state.board, sB.state.board);
  for (const dir of sA.state.target.slice()) { sA.tap(dir); }
  assert.equal(sA.state.outcome, 1);
  assert.equal(data.isDailyChallengeCompleted('2026-12-05'), true);
  sA.dispose(); sB.dispose();

  // Survives reboot
  data.flushNow();
  const reboot = fixture(Object.fromEntries(f.values));
  reboot.data().init({});
  assert.deepEqual(reboot.data().getDailyChallengeDates(), [
    '2026-12-01', '2026-12-02', '2026-12-03', '2026-12-04', '2026-12-05'
  ]);
  assert.equal(reboot.data().getDailyChallengeStreak(new Date(2026, 11, 5, 12, 0).getTime()), 5);
});

test('GameDataManager normal writes stay at 6 when daily challenge is untouched', () => {
  const f = fixture();
  const data = f.data();
  data.init({});
  data.updateHighScore('snake', 50);
  data.flushNow();
  assert.equal(f.store.writes, 6);
});

test('Backup export/import round-trips all data across simulated reboot and rejects corrupted inputs atomically', () => {
  const initial = {
    highScores: JSON.stringify({ tictactoe: 777 }),
    playTimesMs: JSON.stringify({ tictactoe: 5000 })
  };
  const f = fixture(initial);
  const data = f.data();
  data.init({});
  data.updateHighScore('snake', 420);
  data.addPlayTime('snake', 12000);
  data.recordGameStarted('snake');
  data.recordMode('sokoban', 'star_1', 3);
  data.toggleFavorite('sudoku');
  data.recordPlayDate(new Date(2026, 11, 25, 12, 0).getTime());
  data.recordDailyChallengeCompleted('2026-12-25', 900);
  data.setTextSetting('themeMode', 'dark');
  data.setSoundVolume(35, true);
  data.setSetting('hapticsEnabled', false);
  data.setSavedGame('2048', '{"version":1,"test":"2048"}');
  data.setSavedGame('sudoku', '{"version":1,"test":"sudoku"}');
  data.setSavedGame('spider', '{"version":1,"test":"spider"}');
  data.flushNow();

  const backupJson = data.exportBackupJson(true);
  assert.ok(backupJson.length > 0 && backupJson.length < 524288);

  // Wipe local state completely.
  data.clearPlayData();
  data.resetSettings();
  assert.equal(data.getGameById('snake').highScore, 0);
  assert.equal(data.getDailyChallengeDates().length, 0);
  assert.equal(data.getSavedGame('2048'), '');
  assert.equal(data.getThemeMode(), 'system');

  // Reject malformed inputs without touching current state.
  for (const bad of [
    '',
    'not json',
    'x'.repeat(524289),
    JSON.stringify({ version: 2, app: 'LittleGames' }),
    JSON.stringify({ version: 1, app: 'OtherApp' }),
    JSON.stringify({ version: 1, app: 'LittleGames', highScores: [] })
  ]) {
    const fail = data.importBackupJson(bad);
    assert.equal(fail.ok, false);
    assert.equal(data.getGameById('snake').highScore, 0);
    assert.equal(data.getThemeMode(), 'system');
  }

  // Restore from backup and verify everything survives a reboot.
  const res = data.importBackupJson(backupJson);
  assert.equal(res.ok, true);
  assert.equal(res.importedDailyChallenges, 1);
  assert.equal(res.importedSaves, 3);

  const reboot = fixture(Object.fromEntries(f.values));
  const rData = reboot.data();
  rData.init({});
  assert.equal(rData.getGameById('snake').highScore, 420);
  assert.equal(rData.getGameById('snake').playTimeMs, 12000);
  assert.equal(rData.getPlayCount('snake'), 1);
  assert.equal(rData.archivedModeScore('tictactoe'), 777, 'retired archived score preserved');
  assert.equal(rData.getModeScore('sokoban', 'star_1'), 3);
  assert.deepEqual(rData.getFavoriteGameIds(), ['sudoku']);
  assert.equal(rData.isDailyChallengeCompleted('2026-12-25'), true);
  assert.equal(rData.getThemeMode(), 'dark');
  assert.equal(rData.getSoundVolume(), 35);
  assert.equal(rData.getSetting('hapticsEnabled', true), false);
  assert.equal(rData.getSavedGame('2048'), '{"version":1,"test":"2048"}');
  assert.equal(rData.getSavedGame('sudoku'), '{"version":1,"test":"sudoku"}');
  assert.equal(rData.getSavedGame('spider'), '{"version":1,"test":"spider"}');
});

let failed = 0;
for (const entry of tests) {
  try { entry.run(); console.log('PASS ' + entry.name); }
  catch (err) { failed++; console.error('FAIL ' + entry.name + '\n' + err.stack); }
}
console.log(`${tests.length - failed}/${tests.length} v1.2.0 daily challenge & backup checks passed.`);
process.exitCode = failed ? 1 : 0;
