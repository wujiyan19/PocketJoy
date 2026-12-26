const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { fixture } = require('./test-performance.cjs');
const { shortestRoute } = require('./test-sokoban-levels.cjs');

const root = path.resolve(__dirname, '..');
const tests = [];
const test = (name, run) => tests.push({ name, run });

const specFor = (dc, gameId) => {
  for (let day = 1; day <= 31; day++) {
    const spec = dc.dailyChallengeForDate('2026-12-' + String(day).padStart(2, '0'));
    if (spec.gameId === gameId) return spec;
  }
  throw new Error('No daily spec found for ' + gameId);
};

const rebootFixture = f => {
  const next = fixture(Object.fromEntries(f.values));
  next.data().init({});
  return next;
};

function makeRealSaves(f) {
  const data = f.data();
  const s2048 = f.vm('Game2048ViewModel', f.rng(11));
  s2048.newGame();
  assert.equal(s2048.swipeLeft() || s2048.swipeDown() || s2048.swipeRight() || s2048.swipeUp(), true);
  s2048.dispose();

  const sudoku = f.vm('SudokuViewModel', f.rng(12));
  sudoku.newGame();
  const emptyIdx = sudoku.board.findIndex(v => v === 0);
  sudoku.selectCell(Math.floor(emptyIdx / 9), emptyIdx % 9);
  sudoku.setNumber(1);
  sudoku.dispose();

  const mines = f.vm('MinesweeperViewModel', f.rng(13));
  mines.difficulty = 'normal';
  mines.newGame();
  mines.reveal(5, 5);
  mines.dispose();

  const m3 = f.vm('Match3ViewModel', f.rng(14));
  m3.startGame();
  const hint = m3.rules.findHintMove(m3.board, m3.specials);
  m3.onGemClick(hint[0], hint[1]);
  m3.onGemClick(hint[2], hint[3]);
  m3.dispose();

  const spider = f.vm('ExpansionViewModel');
  spider.init('spider');
  spider.startGame();
  spider.tap(900);
  spider.dispose();

  const lights = f.vm('CollectionViewModel');
  lights.init('lights');
  lights.startGame();
  lights.tap(0);
  lights.dispose();

  const sokoban = f.vm('ExpansionViewModel');
  sokoban.init('sokoban');
  sokoban.startGame();
  sokoban.selectSokobanLevel(1);
  const route = shortestRoute(f.load('entry/src/main/ets/model/game/SokobanLevels.ets').SOKOBAN_LEVELS[0].rows);
  sokoban.tap(route[0]);
  sokoban.dispose();

  data.flushNow();
  return {
    '2048': data.getSavedGame('2048'),
    sudoku: data.getSavedGame('sudoku'),
    minesweeper: data.getSavedGame('minesweeper'),
    match3: data.getSavedGame('match3'),
    spider: data.getSavedGame('spider'),
    lights: data.getSavedGame('lights'),
    sokoban: data.getSavedGame('sokoban')
  };
}

function resumeAndVerify(f, gameId) {
  const { COLLECTION_IDS } = f.load('entry/src/main/ets/model/game/CollectionModel.ets');
  let vm;
  if (gameId === '2048') vm = f.vm('Game2048ViewModel', f.rng(91));
  else if (gameId === 'sudoku') vm = f.vm('SudokuViewModel', f.rng(92));
  else if (gameId === 'minesweeper') vm = f.vm('MinesweeperViewModel', f.rng(93));
  else if (gameId === 'match3') vm = f.vm('Match3ViewModel', f.rng(94));
  else if (gameId === 'snake') vm = f.vm('SnakeViewModel', f.rng(95));
  else if (gameId === 'tetris') vm = f.vm('TetrisViewModel', f.rng(96));
  else if (gameId === 'brickbreaker') vm = f.vm('BrickBreakerViewModel', f.rng(97));
  else if (gameId === 'whackmole') vm = f.vm('WhackMoleViewModel', f.rng(98));
  else if (gameId === 'guessnumber') vm = f.vm('GuessNumberViewModel', f.rng(99));
  else if (gameId === 'klotski') vm = f.vm('KlotskiViewModel', f.rng(100));
  else if (gameId === 'memorycard') vm = f.vm('MemoryCardViewModel', f.rng(101));
  else if (gameId === 'slidepuzzle') vm = f.vm('SlidePuzzleViewModel', f.rng(102));
  else if (COLLECTION_IDS.includes(gameId)) { vm = f.vm('CollectionViewModel'); vm.init(gameId); }
  else { vm = f.vm('ExpansionViewModel'); vm.init(gameId); }
  assert.equal(vm.offerSavedGame(), true, gameId + ' must be resumable after restore');
  assert.equal(vm.resumePending, true, gameId + ' resumePending should block');
  vm.continueSavedGame();
  assert.equal(vm.resumePending, false, gameId + ' continueSavedGame should clear prompt');
  vm.dispose();
}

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

test('DailyChallenge seeds all 5 games deterministically, locks rules, preserves normal saves on restart/retry/difficulty/level/new-puzzle, and survives reboot', async () => {
  const f = fixture();
  const data = f.data();
  data.init({});
  const dc = f.load('entry/src/main/ets/common/DailyChallenge.ets');
  const sokoLevels = f.load('entry/src/main/ets/model/game/SokobanLevels.ets').SOKOBAN_LEVELS;

  const normalSaves = makeRealSaves(f);
  for (const id of ['sudoku', 'minesweeper', '2048', 'match3', 'sokoban']) {
    assert.ok(normalSaves[id].length > 0, id + ' normal save must exist');
  }

  // 1. Sudoku: daily async, restart, newGame, newGameAsync, changeDifficulty all lock daily & preserve normal save
  const sudokuSpec = specFor(dc, 'sudoku');
  const sd = f.vm('SudokuViewModel', f.rng(2));
  const sdRef = f.vm('SudokuViewModel', f.rng(99));
  sdRef.startDailyChallenge(sudokuSpec);
  const job1 = sd.startDailyChallengeAsync(sudokuSpec);
  const task1 = f.tasks.at(-1);
  task1.resolve(task1.task.callback(...task1.task.args));
  await job1;
  assert.deepEqual(sd.board, sdRef.board);
  assert.equal(sd.dailyChallengeDate, sudokuSpec.dateKey);
  assert.equal(data.getSavedGame('sudoku'), normalSaves.sudoku);

  sd.changeDifficulty('easy');
  assert.equal(sd.difficulty, sudokuSpec.difficulty);
  assert.equal(sd.dailyChallengeDate, sudokuSpec.dateKey);
  assert.equal(data.getSavedGame('sudoku'), normalSaves.sudoku);

  const editIdx = sd.board.findIndex(v => v === 0);
  sd.selectCell(Math.floor(editIdx / 9), editIdx % 9);
  sd.setNumber(1);
  sd.restartGame();
  assert.deepEqual(sd.board, sdRef.board);
  assert.equal(sd.dailyChallengeDate, sudokuSpec.dateKey);
  assert.equal(data.getSavedGame('sudoku'), normalSaves.sudoku);

  const job2 = sd.newGameAsync();
  const task2 = f.tasks.at(-1);
  task2.resolve(task2.task.callback(...task2.task.args));
  await job2;
  assert.deepEqual(sd.board, sdRef.board);
  assert.equal(sd.dailyChallengeDate, sudokuSpec.dateKey);
  assert.equal(data.getSavedGame('sudoku'), normalSaves.sudoku);

  const solution = sd.rules.solveUnique(sd.puzzle);
  for (let i = 0; i < 81; i++) {
    if (!sd.isFixed(Math.floor(i / 9), i % 9)) {
      sd.selectCell(Math.floor(i / 9), i % 9);
      sd.setNumber(solution[i]);
    }
  }
  assert.equal(sd.dailyChallengeCompleted, true);
  assert.equal(data.isDailyChallengeCompleted(sudokuSpec.dateKey), true);
  sd.dispose(); sdRef.dispose();
  assert.equal(data.getSavedGame('sudoku'), normalSaves.sudoku);

  // 2. Minesweeper: locks difficulty, deterministic minefield across restarts, preserves normal save
  const mineSpec = specFor(dc, 'minesweeper');
  const m = f.vm('MinesweeperViewModel', f.rng(3));
  m.startDailyChallenge(mineSpec);
  const mRows = m.rows();
  const mMines = m.getMineCount();
  m.changeDifficulty('easy');
  assert.equal(m.difficulty, mineSpec.difficulty);
  assert.equal(m.rows(), mRows);
  assert.equal(m.getMineCount(), mMines);
  m.reveal(5, 5);
  const firstMinefield = JSON.stringify(m.board);
  m.startGame();
  assert.equal(m.dailyChallengeDate, mineSpec.dateKey);
  m.reveal(5, 5);
  assert.equal(JSON.stringify(m.board), firstMinefield, 'same first tap after daily restart must reproduce minefield');
  m.onAppHidden();
  assert.equal(data.getSavedGame('minesweeper'), normalSaves.minesweeper);
  for (let r = 0; r < m.rows(); r++) {
    for (let c = 0; c < m.cols(); c++) {
      if (!m.isMine(r, c) && !m.isRevealed(r, c)) m.reveal(r, c);
    }
  }
  assert.equal(data.isDailyChallengeCompleted(mineSpec.dateKey), true);
  m.dispose();
  assert.equal(data.getSavedGame('minesweeper'), normalSaves.minesweeper);

  // 3. 2048: locks difficulty, same opening tiles after restart, preserves normal save
  const g2048Spec = specFor(dc, '2048');
  const g = f.vm('Game2048ViewModel', f.rng(4));
  g.startDailyChallenge(g2048Spec);
  const gOpening = JSON.stringify(g.board);
  g.changeDifficulty('easy');
  assert.equal(g.difficulty, g2048Spec.difficulty);
  assert.equal(g.dailyChallengeDate, g2048Spec.dateKey);
  assert.equal(JSON.stringify(g.board), gOpening);
  g.swipeRight();
  g.startGame();
  assert.equal(g.dailyChallengeDate, g2048Spec.dateKey);
  assert.equal(JSON.stringify(g.board), gOpening);
  g.board = [[512, 512, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0], [0, 0, 0, 0]];
  g.score = 0;
  assert.equal(g.swipeLeft(), true);
  assert.equal(g.dailyChallengeCompleted, true);
  assert.equal(data.isDailyChallengeCompleted(g2048Spec.dateKey), true);
  g.onAppHidden();
  g.dispose();
  assert.equal(data.getSavedGame('2048'), normalSaves['2048']);

  // 4. Match3: restart keeps daily date & identical board, preserves normal save
  const m3Spec = specFor(dc, 'match3');
  const c = f.vm('Match3ViewModel', f.rng(5));
  c.startDailyChallenge(m3Spec);
  const m3Opening = JSON.stringify(c.board);
  const hint = c.rules.findHintMove(c.board, c.specials);
  c.onGemClick(hint[0], hint[1]);
  c.onGemClick(hint[2], hint[3]);
  c.startGame();
  assert.equal(c.dailyChallengeDate, m3Spec.dateKey);
  assert.equal(JSON.stringify(c.board), m3Opening);
  assert.equal(data.getSavedGame('match3'), normalSaves.match3);
  const hint2 = c.rules.findHintMove(c.board, c.specials);
  c.score = 1190;
  c.onGemClick(hint2[0], hint2[1]);
  c.onGemClick(hint2[2], hint2[3]);
  c.onAppHidden();
  assert.equal(c.dailyChallengeCompleted, true);
  assert.equal(data.isDailyChallengeCompleted(m3Spec.dateKey), true);
  c.dispose();
  assert.equal(data.getSavedGame('match3'), normalSaves.match3);

  // 5. Sokoban: restart keeps daily date & board, locks difficulty/level/mode, preserves normal save
  const sokoSpec = specFor(dc, 'sokoban');
  const s = f.vm('ExpansionViewModel');
  s.init('sokoban');
  s.startDailyChallenge(sokoSpec);
  const sokoOpening = JSON.stringify(s.state.board);
  s.changeDifficulty('easy');
  s.selectSokobanLevel(1);
  s.changeMode('other');
  assert.equal(s.dailyChallengeDate, sokoSpec.dateKey);
  assert.equal(s.difficulty, sokoSpec.difficulty);
  assert.equal(s.sokobanLevel, 0);
  assert.equal(JSON.stringify(s.state.board), sokoOpening);
  s.tap(s.state.target[0]);
  s.startGame();
  assert.equal(s.dailyChallengeDate, sokoSpec.dateKey);
  assert.equal(JSON.stringify(s.state.board), sokoOpening);
  assert.equal(data.getSavedGame('sokoban'), normalSaves.sokoban);
  s.onAppHidden();
  assert.equal(data.getSavedGame('sokoban'), normalSaves.sokoban);
  s.onAppShown();
  for (const dir of s.state.target.slice()) s.tap(dir);
  assert.equal(s.state.outcome, 1);
  assert.equal(data.isDailyChallengeCompleted(sokoSpec.dateKey), true);
  s.dispose();
  assert.equal(data.getSavedGame('sokoban'), normalSaves.sokoban);
  assert.ok(sokoLevels.length > 0);

  // Reboot and verify completions + all 5 normal saves remain byte-identical and genuinely resumable
  data.flushNow();
  const reboot = rebootFixture(f);
  assert.deepEqual(
    reboot.data().getDailyChallengeDates().sort(),
    [sudokuSpec.dateKey, mineSpec.dateKey, g2048Spec.dateKey, m3Spec.dateKey, sokoSpec.dateKey].sort()
  );
  for (const id of ['sudoku', 'minesweeper', '2048', 'match3', 'sokoban']) {
    assert.equal(reboot.data().getSavedGame(id), normalSaves[id], id + ' normal save must match after reboot');
    resumeAndVerify(reboot, id);
  }
});

test('DailyChallenge continuation preserves identity across devices, protects target normal save, and rejects unsafe or tampered payloads with user feedback', async () => {
  const dc = fixture().load('entry/src/main/ets/common/DailyChallenge.ets');
  const routes = {
    '2048': 'Game2048Page',
    sudoku: 'SudokuPage',
    minesweeper: 'MinesweeperPage',
    match3: 'Match3Page',
    sokoban: 'Expansion_sokoban'
  };

  for (const id of ['2048', 'sudoku', 'minesweeper', 'match3', 'sokoban']) {
    const spec = specFor(dc, id);
    const src = fixture();
    src.data().init({});
    let sender;
    if (id === '2048') {
      sender = src.vm('Game2048ViewModel', src.rng(13));
      sender.startDailyChallenge(spec);
      sender.swipeRight(); sender.swipeUp();
    } else if (id === 'sudoku') {
      sender = src.vm('SudokuViewModel', src.rng(13));
      sender.startDailyChallenge(spec);
      const idx = sender.board.findIndex(v => v === 0);
      sender.selectCell(Math.floor(idx / 9), idx % 9); sender.setNumber(2);
    } else if (id === 'minesweeper') {
      sender = src.vm('MinesweeperViewModel', src.rng(13));
      sender.startDailyChallenge(spec);
      sender.reveal(5, 5);
    } else if (id === 'match3') {
      sender = src.vm('Match3ViewModel', src.rng(13));
      sender.startDailyChallenge(spec);
      const hint = sender.rules.findHintMove(sender.board, sender.specials);
      sender.onGemClick(hint[0], hint[1]); sender.onGemClick(hint[2], hint[3]);
    } else {
      sender = src.vm('ExpansionViewModel');
      sender.init('sokoban');
      sender.startDailyChallenge(spec);
      sender.tap(sender.state.target[0]);
    }

    const srcBus = src.load('entry/src/main/ets/common/GameLifecycleBus.ets').GameLifecycleBus;
    const srcApp = src.load('entry/src/main/ets/common/AppContinuation.ets').AppContinuation;
    srcBus.attach(sender);
    srcBus.setPageVisible(id, true);
    srcApp.connect(() => ({ tab: 0, paths: [routes[id]] }), () => {});
    const captured = srcApp.capture();
    const parsedEnvelope = JSON.parse(captured);
    assert.equal(parsedEnvelope.dailyChallengeDate, spec.dateKey);

    // Prepare target device with an existing normal save for the same game
    const dst = fixture();
    dst.data().init({});
    const targetNormalSaves = makeRealSaves(dst);
    const dstNormal = targetNormalSaves[id];
    assert.ok(dstNormal.length > 0);

    const dstApp = dst.load('entry/src/main/ets/common/AppContinuation.ets').AppContinuation;
    const dstTransfer = dst.load('entry/src/main/ets/common/GameSessionTransfer.ets').GameSessionTransfer;
    dstApp.connect(() => ({ tab: 0, paths: [] }), state => dstTransfer.prepare(state.gameId, state.gamePayload));
    assert.equal(dstApp.receive(captured), true, id + ' valid daily continuation must be accepted');

    let receiver;
    if (id === '2048') receiver = dst.vm('Game2048ViewModel', dst.rng(2));
    else if (id === 'sudoku') receiver = dst.vm('SudokuViewModel', dst.rng(2));
    else if (id === 'minesweeper') receiver = dst.vm('MinesweeperViewModel', dst.rng(2));
    else if (id === 'match3') receiver = dst.vm('Match3ViewModel', dst.rng(2));
    else { receiver = dst.vm('ExpansionViewModel'); receiver.init('sokoban'); }

    assert.equal(dstTransfer.restore(receiver), true, id + ' transfer.restore must succeed');
    assert.equal(receiver.dailyChallengeDate, spec.dateKey, id + ' must keep daily date');
    if (id !== 'match3') {
      assert.equal(receiver.difficulty, spec.difficulty, id + ' must keep daily difficulty');
    }

    if (receiver.saveCurrentGame) receiver.saveCurrentGame();
    receiver.onAppHidden();
    receiver.dispose();
    dst.data().flushNow();
    const dstReboot = rebootFixture(dst);
    assert.equal(dstReboot.data().getSavedGame(id), dstNormal, id + ' receiver normal save must stay byte-identical');
    resumeAndVerify(dstReboot, id);

    // Local save must reject snapshots carrying dailyChallenge identity
    const dailyPayload = sender.exportContinuation();
    const localReject = dst.vm(
      id === '2048' ? 'Game2048ViewModel' :
        id === 'sudoku' ? 'SudokuViewModel' :
          id === 'minesweeper' ? 'MinesweeperViewModel' :
            id === 'match3' ? 'Match3ViewModel' : 'ExpansionViewModel'
    );
    if (id === 'sokoban') localReject.init('sokoban');
    dst.data().setSavedGame(id, dailyPayload);
    assert.equal(localReject.offerSavedGame(), false, id + ' offerSavedGame must reject daily snapshot');
    localReject.dispose();

    // Tampered dailyChallenge payloads must be rejected
    const withoutEnvelopeDate = { ...parsedEnvelope };
    delete withoutEnvelopeDate.dailyChallengeDate;
    assert.equal(dstApp.receive(JSON.stringify(withoutEnvelopeDate)), false);

    const tamperedInner = JSON.parse(parsedEnvelope.gamePayload);
    tamperedInner.dailyChallenge.seed += 1;
    assert.equal(dstApp.receive(JSON.stringify({ ...parsedEnvelope, gamePayload: JSON.stringify(tamperedInner) })), false);

    const wrongDiffInner = JSON.parse(parsedEnvelope.gamePayload);
    wrongDiffInner.dailyChallenge.difficulty = 'easy';
    assert.equal(dstApp.receive(JSON.stringify({ ...parsedEnvelope, gamePayload: JSON.stringify(wrongDiffInner) })), false);

    srcApp.disconnect();
    dstApp.disconnect();
    sender.dispose();
  }

  // Tampered Minesweeper legacy 9x9 claiming daily normal (12x12) must be rejected
  const mSrc = fixture();
  mSrc.data().init({});
  const mSpec = specFor(dc, 'minesweeper');
  const mVm = mSrc.vm('MinesweeperViewModel', mSrc.rng(7));
  mVm.difficulty = 'easy';
  mVm.newGame();
  const mBad = JSON.parse(mVm.exportContinuation());
  mBad.difficulty = mSpec.difficulty;
  mBad.dailyChallenge = { dateKey: mSpec.dateKey, seed: mSpec.seed, difficulty: mSpec.difficulty, targetScore: mSpec.targetScore };
  assert.equal(mVm.importContinuation(JSON.stringify(mBad), true), false);
  mVm.dispose();

  // Tampered Sokoban campaign level claiming daily challenge must be rejected
  const skSrc = fixture();
  skSrc.data().init({});
  const skSpec = specFor(dc, 'sokoban');
  const skVm = skSrc.vm('ExpansionViewModel');
  skVm.init('sokoban');
  skVm.startGame();
  skVm.selectSokobanLevel(1);
  const skBad = JSON.parse(skVm.exportContinuation());
  skBad.dailyChallenge = { dateKey: skSpec.dateKey, seed: skSpec.seed, difficulty: skSpec.difficulty, targetScore: skSpec.targetScore };
  assert.equal(skVm.importContinuation(JSON.stringify(skBad), true), false);
  skVm.dispose();

  // Unsafe daily continuation triggers EntryAbility.onContinue REJECT + rejectHandler message
  const rej = fixture();
  rej.data().init({});
  rej.native['@kit.MediaKit'] = {};
  rej.native['@kit.AudioKit'] = {};
  rej.native['@kit.LocalizationKit'] = {};
  rej.native['@kit.FormKit'] = {};
  const ability = rej.native['@kit.AbilityKit'];
  ability.UIAbility = class { constructor() { this.context = { setMissionContinueState() { return Promise.resolve(); } }; } };
  ability.AbilityConstant = { LaunchReason: { CONTINUATION: 1 }, ContinueState: { ACTIVE: 1, INACTIVE: 0 }, OnContinueResult: { AGREE: 0, REJECT: 1 } };
  ability.wantConstant = { Params: { SUPPORT_CONTINUE_PAGE_STACK_KEY: 'ohos.extra.param.key.supportContinuePageStack' } };
  const app = rej.load('entry/src/main/ets/common/AppContinuation.ets').AppContinuation;
  const bus = rej.load('entry/src/main/ets/common/GameLifecycleBus.ets').GameLifecycleBus;
  const EntryAbility = rej.load('entry/src/main/ets/entryability/EntryAbility.ets').default;
  const badDaily = rej.vm('Game2048ViewModel', rej.rng(1));
  const gSpec = specFor(dc, '2048');
  badDaily.startDailyChallenge(gSpec);
  badDaily.difficulty = 'easy'; // force inconsistent daily state
  bus.attach(badDaily);
  const reasons = [];
  app.setRejectHandler(reason => reasons.push(reason));
  app.connect(() => ({ tab: 0, paths: ['Game2048Page'] }), () => {});
  const entry = new EntryAbility();
  assert.equal(entry.onContinue({}), ability.AbilityConstant.OnContinueResult.REJECT);
  assert.deepEqual(reasons, [dc.DAILY_CONTINUATION_UNSUPPORTED]);
  app.disconnect();
  badDaily.dispose();
});

test('Exit confirmation descriptions never promise resume for daily challenges, reaction, or unsaved games', () => {
  const f = fixture();
  const data = f.data();
  data.init({});
  const dc = f.load('entry/src/main/ets/common/DailyChallenge.ets');
  const { LocalGameSave, ExitPromptMode } = f.load('entry/src/main/ets/common/LocalGameSave.ets');

  // 5 daily challenges -> DAILY_CHALLENGE
  for (const id of ['2048', 'sudoku', 'minesweeper', 'match3', 'sokoban']) {
    const spec = specFor(dc, id);
    const vm = id === '2048' ? f.vm('Game2048ViewModel', f.rng(1))
      : id === 'sudoku' ? f.vm('SudokuViewModel', f.rng(1))
        : id === 'minesweeper' ? f.vm('MinesweeperViewModel', f.rng(1))
          : id === 'match3' ? f.vm('Match3ViewModel', f.rng(1))
            : f.vm('ExpansionViewModel');
    if (id === 'sokoban') vm.init('sokoban');
    vm.startDailyChallenge(spec);
    assert.equal(vm.willSaveOnExit(), false, id + ' daily willSaveOnExit must be false');
    assert.equal(LocalGameSave.exitPromptMode(id, true, vm.willSaveOnExit()), ExitPromptMode.DAILY_CHALLENGE);
    assert.equal(LocalGameSave.exitDescription(id, true, vm.willSaveOnExit()), 'app.string.daily_challenge_exit_desc');
    vm.dispose();
  }

  // reaction never saves
  const rx = f.vm('CollectionViewModel');
  rx.init('reaction'); rx.startGame(); rx.tap(0);
  assert.equal(rx.willSaveOnExit(), false);
  assert.equal(LocalGameSave.exitPromptMode('reaction', false, rx.willSaveOnExit()), ExitPromptMode.NO_SAVE);
  assert.equal(LocalGameSave.exitDescription('reaction', false, rx.willSaveOnExit()), 'app.string.exit_confirm_desc');
  rx.dispose();

  // match3 without moves does not save
  const freshM3 = f.vm('Match3ViewModel', f.rng(2));
  freshM3.startGame();
  assert.equal(freshM3.willSaveOnExit(), false);
  assert.equal(LocalGameSave.exitDescription('match3', false, freshM3.willSaveOnExit()), 'app.string.exit_confirm_desc');
  freshM3.dispose();

  // normal 2048 with progress promises save and actually resumes after reboot
  const n2048 = f.vm('Game2048ViewModel', f.rng(3));
  n2048.newGame(); n2048.swipeLeft();
  assert.equal(n2048.willSaveOnExit(), true);
  assert.equal(LocalGameSave.exitDescription('2048', false, n2048.willSaveOnExit()), 'app.string.save_exit_desc');
  n2048.dispose();
  data.flushNow();
  resumeAndVerify(rebootFixture(f), '2048');
});

test('GameDataManager normal writes stay at 6 when daily challenge is untouched', () => {
  const f = fixture();
  const data = f.data();
  data.init({});
  data.updateHighScore('snake', 50);
  data.flushNow();
  assert.equal(f.store.writes, 6);
});

test('Backup export/import round-trips real saves and emulator sample, allows omitted savedGames, rejects malformed/corrupt inputs with zero side effects', () => {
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
  const realSaves = makeRealSaves(f);
  data.flushNow();

  const backupJson = data.exportBackupJson(true);
  const backupNoSavesJson = data.exportBackupJson(false);
  assert.ok(backupJson.length > 0 && backupJson.length < 524288);
  assert.equal(JSON.parse(backupNoSavesJson).savedGames, undefined);

  // Set up non-empty old state to confirm failed imports never wipe or partially overwrite old data
  data.clearPlayData();
  data.resetSettings();
  data.updateHighScore('snake', 88);
  data.toggleFavorite('2048');
  data.setTextSetting('themeMode', 'light');
  const sentinel2048 = f.vm('Game2048ViewModel', f.rng(55));
  sentinel2048.newGame(); sentinel2048.swipeLeft(); sentinel2048.dispose();
  data.flushNow();
  const oldSave2048 = data.getSavedGame('2048');
  const oldTimers = f.clock.count();

  const parsedValid = JSON.parse(backupJson);
  const missingField = { ...parsedValid };
  delete missingField.settings;
  const unknownSetting = { ...parsedValid, settings: { ...parsedValid.settings, bogusKey: true } };
  const badHighScore = { ...parsedValid, highScores: { snake: 99999, bad_game: 10 } };
  const badNested = { ...parsedValid, savedGames: { ...parsedValid.savedGames, '2048': '{"version":1,"test":"2048"}' } };
  const reactionSave = { ...parsedValid, savedGames: { ...parsedValid.savedGames, reaction: '{"version":1}' } };
  const dailySave = f.vm('Game2048ViewModel', f.rng(21));
  const dc = f.load('entry/src/main/ets/common/DailyChallenge.ets');
  dailySave.startDailyChallenge(specFor(dc, '2048'));
  const dailyPayload = dailySave.exportContinuation();
  dailySave.dispose();
  const withDailySave = { ...parsedValid, savedGames: { ...parsedValid.savedGames, '2048': dailyPayload } };
  const finished2048 = JSON.parse(realSaves['2048']);
  finished2048.status = 'over';
  const withFinishedSave = { ...parsedValid, savedGames: { ...parsedValid.savedGames, '2048': JSON.stringify(finished2048) } };
  const highScoreOnlySideEffect = {
    ...parsedValid,
    highScores: { snake: 999999 },
    savedGames: { ...parsedValid.savedGames, '2048': JSON.stringify({ ...JSON.parse(realSaves['2048']), highScore: 888888, board: [] }) }
  };

  for (const bad of [
    '',
    'not json',
    'x'.repeat(524289),
    JSON.stringify({ version: 2, app: 'LittleGames' }),
    JSON.stringify({ version: 1, app: 'OtherApp' }),
    JSON.stringify({ version: 1, app: 'LittleGames' }),
    JSON.stringify({ version: 1, app: 'LittleGames', highScores: [] }),
    JSON.stringify(missingField),
    JSON.stringify(unknownSetting),
    JSON.stringify(badHighScore),
    JSON.stringify(badNested),
    JSON.stringify(reactionSave),
    JSON.stringify(withDailySave),
    JSON.stringify(withFinishedSave),
    JSON.stringify(highScoreOnlySideEffect)
  ]) {
    const fail = data.importBackupJson(bad);
    assert.equal(fail.ok, false, 'must reject invalid backup: ' + bad.slice(0, 80));
    assert.equal(data.getGameById('snake').highScore, 88);
    assert.equal(data.getThemeMode(), 'light');
    assert.deepEqual(data.getFavoriteGameIds(), ['2048', 'sudoku']);
    assert.equal(data.getSavedGame('2048'), oldSave2048);
    assert.equal(f.clock.count(), oldTimers, 'validation must not leak timers');
  }

  // Backup legitimately omitting savedGames succeeds and clears old saves consistently after reboot
  const noSaveRes = data.importBackupJson(backupNoSavesJson);
  assert.equal(noSaveRes.ok, true);
  assert.equal(noSaveRes.importedSaves, 0);
  const noSaveReboot = rebootFixture(f);
  assert.equal(noSaveReboot.data().getGameById('snake').highScore, 420);
  assert.deepEqual(noSaveReboot.data().getSavedGameIds(), []);

  // Full backup with real saves round-trips and every embedded save actually resumes after reboot
  const res = data.importBackupJson(backupJson);
  assert.equal(res.ok, true);
  assert.equal(res.importedDailyChallenges, 1);
  assert.equal(res.importedSaves, Object.keys(realSaves).length);

  const reboot = rebootFixture(f);
  const rData = reboot.data();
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
  for (const id of Object.keys(realSaves)) {
    assert.equal(rData.getSavedGame(id), realSaves[id]);
    resumeAndVerify(reboot, id);
  }

  // Real emulator exported backup fixture (repo-tracked, PII-free) restores and resumes both 2048 and bubbleshooter
  const samplePath = path.join(root, 'scripts/fixtures/v120-backup-sample.json');
  const sample = fs.readFileSync(samplePath, 'utf8');
  const emu = fixture(); emu.data().init({});
  assert.equal(emu.data().importBackupJson(sample).ok, true);
  const emuReboot = rebootFixture(emu);
  resumeAndVerify(emuReboot, '2048');
  resumeAndVerify(emuReboot, 'bubbleshooter');
});

test('Backup import rolls back completely on putSync failure, flushSync failure, or unavailable storage without mixing old and new data', () => {
  const src = fixture();
  src.data().init({});
  src.data().updateHighScore('snake', 420);
  src.data().toggleFavorite('sudoku');
  src.data().setTextSetting('themeMode', 'dark');
  makeRealSaves(src);
  src.data().flushNow();
  const backup = src.data().exportBackupJson(true);

  for (const failMode of ['first_put', 'later_put', 'flush']) {
    const f = fixture();
    const data = f.data();
    data.init({});
    data.updateHighScore('snake', 70);
    data.toggleFavorite('2048');
    data.setTextSetting('themeMode', 'light');
    data.flushNow();
    const origPut = f.store.putSync;
    const origFlush = f.store.flushSync;
    let shouldFail = true;
    f.store.putSync = function (k, v) {
      if (shouldFail && failMode === 'first_put' && k === 'highScores') throw new Error('mock first put error');
      if (shouldFail && failMode === 'later_put' && k === 'dailyChallengesV1') throw new Error('mock later put error');
      origPut.call(this, k, v);
    };
    f.store.flushSync = function () {
      if (shouldFail && failMode === 'flush') throw new Error('mock flush error');
      origFlush.call(this);
    };

    const res = data.importBackupJson(backup);
    assert.equal(res.ok, false, failMode + ' must fail');
    assert.equal(res.errorCode, 'storage_error');
    shouldFail = false;

    assert.equal(data.getGameById('snake').highScore, 70);
    assert.deepEqual(data.getFavoriteGameIds(), ['2048']);
    assert.equal(data.getThemeMode(), 'light');

    const reboot = rebootFixture(f);
    assert.equal(reboot.data().getGameById('snake').highScore, 70, failMode + ' reboot score must match old');
    assert.deepEqual(reboot.data().getFavoriteGameIds(), ['2048'], failMode + ' reboot favorites must match old');
    assert.equal(reboot.data().getThemeMode(), 'light', failMode + ' reboot theme must match old');
  }

  // Unavailable storage rejects import without touching in-memory data
  const closed = fixture();
  closed.data().init({});
  closed.data().updateHighScore('snake', 55);
  closed.native['@kit.ArkData'].preferences.getPreferencesSync = () => { throw new Error('storage down'); };
  closed.data().init({});
  closed.data().updateHighScore('snake', 55);
  const unavailableRes = closed.data().importBackupJson(backup);
  assert.equal(unavailableRes.ok, false);
  assert.equal(unavailableRes.errorCode, 'storage_unavailable');
  assert.equal(closed.data().getGameById('snake').highScore, 55);
});

test('BackupFileIo enforces bounded chunked read/write, fsync, always closes fd, and rejects oversized or invalid UTF-8 files', () => {
  const f = fixture();
  const files = new Map();
  let nextFd = 10;
  const openFds = new Set();
  let writeChunkLimit = 1024;
  let readChunkLimit = 1024;
  let failWriteZero = false;
  let failFsync = false;
  let hideStatSize = false;

  f.native['@kit.CoreFileKit'] = {
    fileIo: {
      OpenMode: { CREATE: 1, READ_WRITE: 2, TRUNC: 4, READ_ONLY: 8 },
      openSync(uri, mode) {
        const fd = nextFd++;
        if ((mode & 8) !== 0 && !files.has(uri)) throw new Error('ENOENT');
        if ((mode & 4) !== 0 || !files.has(uri)) files.set(uri, Buffer.alloc(0));
        openFds.add(fd);
        return { fd, uri, pos: 0 };
      },
      statSync(fd) {
        if (hideStatSize) throw new Error('stat unavailable');
        const entry = [...openFds].includes(fd) ? files.get(this._fdMap.get(fd)) : Buffer.alloc(0);
        return { size: entry ? entry.length : 0 };
      },
      writeSync(fd, ab) {
        if (failWriteZero) return 0;
        const src = Buffer.from(ab);
        const take = Math.min(src.length, writeChunkLimit);
        const uri = this._fdMap.get(fd);
        files.set(uri, Buffer.concat([files.get(uri), src.subarray(0, take)]));
        return take;
      },
      readSync(fd, ab) {
        const uri = this._fdMap.get(fd);
        const content = files.get(uri);
        const pos = this._fdPos.get(fd) || 0;
        if (pos >= content.length) return 0;
        const take = Math.min(ab.byteLength, readChunkLimit, content.length - pos);
        Buffer.from(ab).set(content.subarray(pos, pos + take), 0);
        this._fdPos.set(fd, pos + take);
        return take;
      },
      fsyncSync() {
        if (failFsync) throw new Error('fsync failed');
      },
      closeSync(fd) {
        openFds.delete(fd);
      },
      _fdMap: new Map(),
      _fdPos: new Map()
    }
  };
  const origOpen = f.native['@kit.CoreFileKit'].fileIo.openSync;
  f.native['@kit.CoreFileKit'].fileIo.openSync = function (uri, mode) {
    const file = origOpen.call(this, uri, mode);
    this._fdMap.set(file.fd, uri);
    this._fdPos.set(file.fd, 0);
    return file;
  };
  f.native['@kit.ArkTS'].util = {
    TextEncoder: class { encodeInto(str) { return new Uint8Array(Buffer.from(str, 'utf8')); } },
    TextDecoder: {
      create(enc, opts) {
        return {
          decodeToString(u8) {
            return new TextDecoder(enc, opts).decode(u8);
          }
        };
      }
    }
  };

  const { BackupFileIo } = f.load('entry/src/main/ets/common/BackupFileIo.ets');
  const payload = JSON.stringify({ hello: '玩趣盒', pad: 'a'.repeat(5000) });
  assert.equal(BackupFileIo.writeBackupFile('file://ok.json', payload, 524288).ok, true);
  assert.equal(openFds.size, 0);
  const readOk = BackupFileIo.readBackupFile('file://ok.json', 524288);
  assert.equal(readOk.ok, true);
  assert.equal(readOk.content, payload);
  assert.equal(openFds.size, 0);

  // Oversized write rejected before opening file
  assert.equal(BackupFileIo.writeBackupFile('file://big.json', 'x'.repeat(524289), 524288).errorCode, 'too_large');
  assert.equal(files.has('file://big.json'), false);

  // Oversized read rejected both with stat and without stat
  files.set('file://huge.json', Buffer.alloc(524289, 97));
  assert.equal(BackupFileIo.readBackupFile('file://huge.json', 524288).errorCode, 'too_large');
  hideStatSize = true;
  readChunkLimit = 16384;
  assert.equal(BackupFileIo.readBackupFile('file://huge.json', 524288).errorCode, 'too_large');
  hideStatSize = false;
  assert.equal(openFds.size, 0);

  // Invalid UTF-8 rejected
  files.set('file://badutf8.json', Buffer.from([0xff, 0xfe, 0xfd]));
  assert.equal(BackupFileIo.readBackupFile('file://badutf8.json', 524288).errorCode, 'invalid_encoding');
  assert.equal(openFds.size, 0);

  // writeSync returning 0 fails and closes fd
  failWriteZero = true;
  assert.equal(BackupFileIo.writeBackupFile('file://zero.json', '{}', 524288).ok, false);
  failWriteZero = false;
  assert.equal(openFds.size, 0);

  // fsyncSync throwing fails and closes fd
  failFsync = true;
  assert.equal(BackupFileIo.writeBackupFile('file://nofsync.json', '{}', 524288).ok, false);
  failFsync = false;
  assert.equal(openFds.size, 0);
});

test('DailyFeaturedViewModel batch refresh and all legitimate app settings round-trip through backup import, reboot, and reject malformed values', () => {
  // Exact repro path from independent review
  const repro = fixture();
  repro.data().init({});
  const rd = repro.data();
  const rv = repro.vm('DailyFeaturedViewModel');
  const fixedDate = new Date(2026, 11, 26); // local 2026-12-26 -> day 20813
  rv.update(rd.getAllGames(), fixedDate);
  const initialIds = rv.recommendations.map(g => g.id);
  rv.refresh(rd.getAllGames(), fixedDate);
  const batch1Ids = rv.recommendations.map(g => g.id);
  const batch1Value = rd.getTextSetting('dailyFeaturedBatch', '');
  assert.match(batch1Value, /^\d+:1$/);
  const reproRaw = rd.exportBackupJson(true);
  assert.equal(rd.importBackupJson(reproRaw).ok, true, 'self-export after refresh must import cleanly');

  // Default new Date() path also round-trips cleanly
  const f = fixture();
  const d = f.data();
  d.init({});
  const v = f.vm('DailyFeaturedViewModel');
  v.update(d.getAllGames());
  v.refresh(d.getAllGames());
  const defaultBatch = d.getTextSetting('dailyFeaturedBatch', '');
  assert.match(defaultBatch, /^\d+:1$/);
  assert.equal(d.importBackupJson(d.exportBackupJson(true)).ok, true);

  // Combine ALL legitimate settings keys written by the app
  d.setSetting('hapticsEnabled', false);
  d.setSetting('soundEnabled', false);
  d.setSoundVolume(42, true);
  d.setTextSetting('themeMode', 'dark');
  d.setTextSetting('defaultDifficulty', 'hard');
  d.setSetting('rememberDifficulty', true);
  d.setSetting('confirmExitEnabled', false);
  d.rememberGameDifficulty('2048', 'easy');
  d.rememberGameDifficulty('minesweeper', 'hard');
  d.setTextSetting('mode_arithmetic', 'compare');
  d.setTextSetting('mode_rhythm', 'beatjump');
  d.setTextSetting('chessSide_chess', 'second');
  d.setTextSetting('chessSide_xiangqi', 'first');
  d.setTextSetting('sokobanMode', 'random');
  // Switch back to batch1Value (from real 2026-12-26 date) and verify full round-trip + reboot
  d.setTextSetting('dailyFeaturedBatch', batch1Value);
  d.flushNow();
  const fullBackup = d.exportBackupJson(true);

  const target = fixture();
  target.data().init({});
  assert.equal(target.data().importBackupJson(fullBackup).ok, true);
  const reboot = rebootFixture(target);
  const rb = reboot.data();
  assert.equal(rb.getSetting('hapticsEnabled', true), false);
  assert.equal(rb.getSetting('soundEnabled', true), false);
  assert.equal(rb.getSoundVolume(), 42);
  assert.equal(rb.getThemeMode(), 'dark');
  assert.equal(rb.getDefaultDifficulty(), 'hard');
  assert.equal(rb.getSetting('rememberDifficulty', false), true);
  assert.equal(rb.getSetting('confirmExitEnabled', true), false);
  assert.equal(rb.getInitialDifficulty('2048'), 'easy');
  assert.equal(rb.getInitialDifficulty('minesweeper'), 'hard');
  assert.equal(rb.getTextSetting('mode_arithmetic', ''), 'compare');
  assert.equal(rb.getTextSetting('mode_rhythm', ''), 'beatjump');
  assert.equal(rb.getTextSetting('chessSide_chess', ''), 'second');
  assert.equal(rb.getTextSetting('chessSide_xiangqi', ''), 'first');
  assert.equal(rb.getTextSetting('sokobanMode', ''), 'random');
  assert.equal(rb.getTextSetting('dailyFeaturedBatch', ''), batch1Value);

  // Rebooted DailyFeaturedViewModel preserves batch 1 and advances cleanly to batch 2 on next refresh
  const rv2 = reboot.vm('DailyFeaturedViewModel');
  rv2.update(rb.getAllGames(), fixedDate);
  assert.deepEqual(rv2.recommendations.map(g => g.id), batch1Ids);
  rv2.refresh(rb.getAllGames(), fixedDate);
  const batch2Value = rb.getTextSetting('dailyFeaturedBatch', '');
  assert.equal(batch2Value.endsWith(':2'), true);
  assert.notDeepEqual(rv2.recommendations.map(g => g.id), batch1Ids);
  assert.notDeepEqual(batch1Ids, initialIds);
  assert.equal(rb.importBackupJson(rb.exportBackupJson(true)).ok, true);

  // Valid boundaries accepted
  const parsedBase = JSON.parse(fullBackup);
  for (const good of ['0:0', '20813:0', '20813:1000000', '100000:1']) {
    const candidate = JSON.parse(JSON.stringify(parsedBase));
    candidate.settings.dailyFeaturedBatch = good;
    const probe = fixture(); probe.data().init({});
    assert.equal(probe.data().importBackupJson(JSON.stringify(candidate)).ok, true, 'valid boundary ' + good);
    assert.equal(probe.data().getTextSetting('dailyFeaturedBatch', ''), good);
  }

  // Malformed dailyFeaturedBatch values and unknown settings keys strictly rejected without altering existing data
  const badValues = [
    '', 'abc', 'abc:1', '20813', '20813:', ':1', '20813:1:2',
    '-1:1', '20813:-1', '20813:1000001', '100001:1',
    '020813:1', '20813:01', ' 20813:1', '20813:1 ', '+20813:1',
    20813, true, null
  ];
  for (const bad of badValues) {
    const candidate = JSON.parse(JSON.stringify(parsedBase));
    candidate.settings.dailyFeaturedBatch = bad;
    const res = rb.importBackupJson(JSON.stringify(candidate));
    assert.equal(res.ok, false, 'must reject bad dailyFeaturedBatch: ' + JSON.stringify(bad));
    assert.equal(res.errorCode, 'invalid_schema');
    assert.equal(rb.getTextSetting('dailyFeaturedBatch', ''), batch2Value);
    assert.equal(rb.getSoundVolume(), 42);
  }
  const unknownKey = JSON.parse(JSON.stringify(parsedBase));
  unknownKey.settings.unexpectedSetting = 'x';
  assert.equal(rb.importBackupJson(JSON.stringify(unknownKey)).errorCode, 'invalid_schema');
  assert.equal(rb.getTextSetting('dailyFeaturedBatch', ''), batch2Value);
});

test('Backup import preserves compatibility across all game families, merged modes, and legacy saved fixtures', () => {
  const f = fixture();
  const data = f.data();
  data.init({});
  const gm = f.load('entry/src/main/ets/common/GameModes.ets');
  const { COLLECTION_IDS } = f.load('entry/src/main/ets/model/game/CollectionModel.ets');
  const { PLAYABLE_EXPANSION_IDS } = f.load('entry/src/main/ets/model/game/ExpansionModel.ets');

  function roundTripGame(label, gameId, payload, checkResume = false) {
    const clean = fixture();
    clean.data().init({});
    clean.data().setSavedGame(gameId, payload);
    const raw = clean.data().exportBackupJson(true);
    const fresh = fixture(); fresh.data().init({});
    const res = fresh.data().importBackupJson(raw);
    assert.equal(res.ok, true, label + ' must import cleanly (got ' + res.errorCode + ')');
    assert.equal(res.importedSaves, 1, label + ' save count');
    if (checkResume) {
      const reboot = rebootFixture(fresh);
      resumeAndVerify(reboot, gameId);
    }
  }

  // 1. Classic standalone games (including special mid-game & legacy shapes)
  {
    const g2048 = f.vm('Game2048ViewModel', f.rng(11));
    g2048.newGame();
    const s = JSON.parse(g2048.exportContinuation());
    s.reached2048 = true; s.board[0][0] = 2048;
    roundTripGame('2048-reached2048', '2048', JSON.stringify(s), true);
    delete s.reached2048;
    roundTripGame('2048-legacy-no-reached', '2048', JSON.stringify(s), true);
    g2048.dispose();

    const sudoku = f.vm('SudokuViewModel', f.rng(12));
    sudoku.newGame();
    const emptyIdx = sudoku.board.findIndex(v => v === 0);
    sudoku.selectCell(Math.floor(emptyIdx / 9), emptyIdx % 9);
    sudoku.toggleNoteMode();
    sudoku.setNumber(3);
    roundTripGame('sudoku-notes', 'sudoku', sudoku.exportContinuation(), true);
    sudoku.dispose();

    const tetris = f.vm('TetrisViewModel', f.rng(13));
    tetris.startGame(); tetris.onAppShown(); tetris.holdPiece(); tetris.softDrop(); tetris.togglePause();
    roundTripGame('tetris-hold-paused', 'tetris', tetris.exportContinuation(), true);
    tetris.dispose();

    const snake = f.vm('SnakeViewModel', f.rng(14));
    snake.startGame(); snake.onAppShown(); snake.turnDown(); snake.stepOnce(); snake.togglePause();
    roundTripGame('snake-paused', 'snake', snake.exportContinuation(), true);
    snake.dispose();

    const bb = f.vm('BrickBreakerViewModel', f.rng(15));
    bb.startGame(); bb.onAppShown(); bb.launchBall(); bb.stepOnce(); bb.togglePause();
    roundTripGame('brickbreaker-launched-paused', 'brickbreaker', bb.exportContinuation(), true);
    bb.dispose();

    const wm = f.vm('WhackMoleViewModel', f.rng(16));
    wm.difficulty = 'easy'; wm.startGame(); wm.onAppShown();
    roundTripGame('whackmole-current', 'whackmole', wm.exportContinuation(), true);
    const wmLegacy = JSON.parse(wm.exportContinuation());
    delete wmLegacy.rulesVersion; wmLegacy.timeLeft = 38;
    roundTripGame('whackmole-legacy-40s', 'whackmole', JSON.stringify(wmLegacy), true);
    wm.dispose();

    const gn = f.vm('GuessNumberViewModel', f.rng(17));
    gn.startGame(); gn.pushDigit('1'); gn.pushDigit('2');
    roundTripGame('guessnumber-partial', 'guessnumber', gn.exportContinuation(), true);
    gn.dispose();

    const kl = f.vm('KlotskiViewModel', f.rng(18));
    kl.startGame();
    roundTripGame('klotski-start', 'klotski', kl.exportContinuation(), true);
    kl.dispose();

    const mc = f.vm('MemoryCardViewModel', f.rng(19));
    mc.startGame(); mc.flipCard(0);
    roundTripGame('memorycard-1flip', 'memorycard', mc.exportContinuation(), true);
    const mcLegacy = JSON.parse(mc.exportContinuation());
    delete mcLegacy.difficultyBest; delete mcLegacy.unclassifiedScore;
    roundTripGame('memorycard-legacy', 'memorycard', JSON.stringify(mcLegacy), true);
    mc.dispose();

    const sp = f.vm('SlidePuzzleViewModel', f.rng(20));
    sp.startGame();
    const spLegacy = JSON.parse(sp.exportContinuation());
    delete spLegacy.difficultyBest; delete spLegacy.unclassifiedScore;
    roundTripGame('slidepuzzle-legacy', 'slidepuzzle', JSON.stringify(spLegacy), true);
    sp.dispose();
  }

  // 2. All Collection games (including merged arithmetic sub-modes)
  for (const modeId of COLLECTION_IDS) {
    const hostId = gm.gameEntryForMode(modeId);
    if (hostId === 'reaction') continue;
    const vm = f.vm('CollectionViewModel');
    vm.init(hostId);
    if (modeId !== hostId) vm.changeMode(modeId);
    vm.startGame();
    roundTripGame('collection-' + hostId + ':' + modeId, hostId, vm.exportContinuation(),
      ['compare', 'nonogram', 'hanoi', 'peg', 'schulte', 'memorysequence'].includes(modeId));
    vm.dispose();
  }

  // 3. All playable Expansion games (including merged beatjump, chess/xiangqi as black, sokoban campaign)
  for (const id of PLAYABLE_EXPANSION_IDS) {
    const hostId = gm.gameEntryForMode(id);
    for (const mode of gm.modesForGame(hostId)) {
      const vm = f.vm('ExpansionViewModel');
      vm.init(hostId);
      if (mode !== hostId) vm.changeMode(mode);
      if ((mode === 'chess' || mode === 'xiangqi') && vm.changeChessSide) vm.changeChessSide(true);
      vm.startGame();
      vm.onAppShown();
      if (vm.state.outcome === 0) {
        roundTripGame('expansion-' + hostId + ':' + mode, hostId, vm.exportContinuation(),
          ['beatjump', 'chess', 'xiangqi', 'spider', 'bubbleshooter'].includes(mode));
      }
      vm.dispose();
    }
  }
  const soko = f.vm('ExpansionViewModel');
  soko.init('sokoban'); soko.startGame(); soko.selectSokobanLevel(1); soko.onAppShown();
  roundTripGame('sokoban-campaign-1', 'sokoban', soko.exportContinuation(), true);
  soko.dispose();

  // 4. All tracked legacy fixtures (Minesweeper v1.1.1, retention legacy saves, toy legacy saves)
  const legacyMines = JSON.parse(fs.readFileSync(path.join(root, 'scripts/fixtures/v111-legacy-minesweeper.json'), 'utf8'));
  for (const diff of ['easy', 'normal', 'hard']) {
    roundTripGame('legacy-minesweeper-' + diff, 'minesweeper', JSON.stringify(legacyMines[diff]), true);
  }
  const retLegacy = JSON.parse(fs.readFileSync(path.join(root, 'scripts/fixtures/retention-legacy-saves.json'), 'utf8'));
  assert.ok(retLegacy.length > 0);
  for (const entry of retLegacy) {
    const hostId = gm.gameEntryForMode(entry.state.id);
    if (hostId === 'reaction') continue;
    const payload = entry.family === 'collection'
      ? JSON.stringify({ version: 1, state: entry.state, recorded: false })
      : JSON.stringify({ version: 1, state: entry.state, recorded: false, paused: false });
    roundTripGame('retention-legacy-' + entry.state.id + '-l' + entry.state.level, hostId, payload, false);
  }
  const toyLegacy = JSON.parse(fs.readFileSync(path.join(root, 'scripts/fixtures/review-legacy-toy-saves.json'), 'utf8'));
  assert.ok(toyLegacy.saves.length > 0);
  for (const st of toyLegacy.saves) {
    const hostId = gm.gameEntryForMode(st.id);
    roundTripGame('toy-legacy-' + st.id + '-l' + st.level, hostId,
      JSON.stringify({ version: 1, state: st, recorded: false, paused: false }), false);
  }
});

test('Clear data strings accurately cover all saves, streaks, daily challenges, and retained items in all 3 locales', () => {
  for (const locale of ['base', 'zh_CN', 'en_US']) {
    const entries = JSON.parse(fs.readFileSync(path.join(root, `entry/src/main/resources/${locale}/element/string.json`), 'utf8')).string;
    const map = new Map(entries.map(e => [e.name, e.value]));
    const desc = map.get('settings_clear_desc');
    const confirm = map.get('settings_clear_confirm');
    assert.ok(desc && confirm);
    assert.equal(/数独和2048|Sudoku\/2048/i.test(desc), false, locale + ' desc must not imply only Sudoku/2048');
    assert.equal(/数独和2048|Sudoku\/2048/i.test(confirm), false, locale + ' confirm must not imply only Sudoku/2048');
    if (locale === 'en_US') {
      assert.ok(/all local saved games/i.test(confirm));
      assert.ok(/streak/i.test(confirm));
      assert.ok(/daily challenge/i.test(confirm));
      assert.ok(/favorites/i.test(confirm));
    } else {
      assert.ok(confirm.includes('所有本地对局存档'));
      assert.ok(confirm.includes('连续游玩'));
      assert.ok(confirm.includes('每日挑战'));
      assert.ok(confirm.includes('收藏'));
    }
    for (const key of [
      'daily_challenge_exit_desc',
      'daily_challenge_rules_locked',
      'continuation_daily_unsupported',
      'settings_backup_import_storage_failed',
      'settings_backup_export_too_large'
    ]) {
      assert.ok(map.get(key)?.length > 0, locale + ':' + key);
    }
  }
});

(async () => {
  let failed = 0;
  for (const entry of tests) {
    try { await entry.run(); console.log('PASS ' + entry.name); }
    catch (err) { failed++; console.error('FAIL ' + entry.name + '\n' + err.stack); }
  }
  console.log(`${tests.length - failed}/${tests.length} v1.2.0 daily challenge & backup checks passed.`);
  process.exitCode = failed ? 1 : 0;
})();
