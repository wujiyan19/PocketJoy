/* Phase 1 audit fix regressions: card softlocks, timers, physics, rules, motion, autosave, and i18n. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { fixture } = require('./test-performance.cjs');
const root = path.resolve(__dirname, '..');
const base = 'entry/src/main/ets/';
const tests = [];
const test = (name, run) => tests.push({ name, run });

test('freecell reserve card can deselect and switch selection without softlocking', () => {
  const f = fixture(), { ExpansionModel } = f.rules('Expansion');
  const m = new ExpansionModel(f.rng(7)); m.start('freecell', 1);
  // Move 4 top cards to reserve cells 8..11.
  for (let col = 0; col < 4; col++) {
    const top = m.state.piles[col].cards.at(-1);
    m.tap(top);
    m.tap(208 + col);
    assert.equal(m.state.piles[8 + col].cards[0], top);
  }
  const c0 = m.state.piles[8].cards[0];
  const c1 = m.state.piles[9].cards[0];
  m.tap(c0); assert.equal(m.state.selected, c0);
  m.tap(c0); assert.equal(m.state.selected, -1); // deselects cleanly
  m.tap(c0); assert.equal(m.state.selected, c0);
  m.tap(c1); assert.equal(m.state.selected, c1); // switches cleanly
});

test('spider allows dealing stock with empty columns when fewer than 10 tableau cards remain', () => {
  const f = fixture(), { ExpansionModel } = f.rules('Expansion');
  const m = new ExpansionModel(f.rng(11)); m.start('spider', 1);
  for (let i = 0; i < 10; i++) m.state.piles[i].cards = [];
  // Leave only 5 cards in tableau across column 0..4, 10 cards in stock.
  m.state.piles[10].cards = Array.from({ length: 10 }, (_, i) => i);
  for (let i = 0; i < 5; i++) m.state.piles[i].cards = [10 + i];
  const stockBefore = m.state.piles[10].cards.length;
  m.tap(900);
  assert.equal(m.state.piles[10].cards.length, stockBefore - 10);
  assert.equal(m.state.piles[9].cards.length, 1);
});

test('solitaire empty stock tap does not increment moves and selection-only taps skip undo history', () => {
  const f = fixture(), { ExpansionModel } = f.rules('Expansion');
  const s = new ExpansionModel(f.rng(5)); s.start('solitaire', 1);
  s.state.piles[0].cards = []; s.state.piles[1].cards = [];
  s.tap(100); assert.equal(s.state.moves, 0); assert.equal(s.canUndo(), false);
  s.start('freecell', 1);
  const top = s.state.piles[0].cards.at(-1);
  s.tap(top); assert.equal(s.state.selected, top);
  assert.equal(s.canUndo(), false); // selection-only does not push undo snapshot
});

test('reaction timer reschedules if woken early instead of freezing on wait', () => {
  const f = fixture(), vm = f.vm('CollectionViewModel');
  vm.init('reaction'); vm.startGame(); vm.tap(0);
  assert.equal(vm.state.phase, 1);
  const target = vm.state.signalAt;
  // Simulate an early clock/timer wakeup by pushing signalAt ahead and advancing past initial delay.
  vm.model.state.signalAt = target + 50;
  vm.sync(false);
  const initialDelay = target - 100000;
  assert.ok(initialDelay > 0);
  f.clock.advance(initialDelay);
  // Must reschedule rather than stall with no timer.
  assert.equal(vm.state.phase, 1);
  assert.equal(f.clock.count(), 1);
  f.clock.advance(60);
  assert.equal(vm.state.phase, 2);
  vm.dispose();
});

test('math quiz fails on 0/10, wins on >=6/10, and binary/targetsum never emit negative choices', () => {
  const f = fixture(), { CollectionModel } = f.rules('Collection');
  for (const id of ['arithmetic', 'compare', 'sequence', 'binary', 'targetsum']) {
    const m = new CollectionModel(f.rng(17)); m.start(id, 1);
    for (let q = 0; q < 10; q++) {
      if (id === 'binary' || id === 'targetsum') {
        const min = id === 'targetsum' ? 1 : 0;
        assert.ok(m.state.choices.every(v => v >= min), `${id} negative choice: ${m.state.choices}`);
      }
      const wrong = m.state.choices.findIndex(v => v !== m.state.answer);
      m.choose(wrong);
    }
    assert.equal(m.state.outcome, 2, `${id} 0/10 must lose`);
    m.start(id, 1);
    for (let q = 0; q < 10; q++) {
      const idx = q < 6 ? m.state.choices.indexOf(m.state.answer) : m.state.choices.findIndex(v => v !== m.state.answer);
      m.choose(idx);
    }
    assert.equal(m.state.outcome, 1, `${id} 6/10 must win`);
  }
});

test('brickbreaker avoids exact vertical bounce, cancels level transition behind confirmExit, and plays wall sound', () => {
  const f = fixture(), { BrickBreakerRules, BallState } = f.rules('BrickBreaker');
  const rules = new BrickBreakerRules();
  const ball = new BallState(BrickBreakerRules.GAME_WIDTH / 2, rules.paddleY() - 5, 0, 5, BrickBreakerRules.BALL_RADIUS);
  const res = rules.step(ball, [], [], BrickBreakerRules.GAME_WIDTH / 2);
  assert.equal(res.wallBounced, true);
  assert.ok(Math.abs(res.ball.vx) > 0.1, 'zero hitOffset must not stay vertical');

  const events = [];
  const { gameSound } = f.load(base + 'common/GameSound.ets');
  gameSound.connect((g, e) => events.push(e), () => {}, () => {});
  gameSound.selectGame('brickbreaker'); gameSound.setVisible(true);
  const vm = f.vm('BrickBreakerViewModel', f.rng(3));
  vm.startGame(); vm.launchBall();
  vm.ball = new BallState(BrickBreakerRules.GAME_WIDTH / 2, rules.paddleY() - 5, 0, 5, BrickBreakerRules.BALL_RADIUS);
  vm.stepOnce();
  assert.ok(events.length >= 2, 'wall bounce should emit ACTION sound');
  vm.nextLevel(); assert.equal(f.clock.count(), 1);
  assert.equal(vm.requestBack(), true); assert.equal(f.clock.count(), 0);
  vm.dismissExitConfirm(); assert.equal(f.clock.count(), 1);
  vm.dispose();
});

test('combat ignores bottom-edge remote hits in tanks/survival and never counts collisions as kills', () => {
  const f = fixture(), { ExpansionModel } = f.rules('Expansion');
  const { ExpansionPiece } = f.load(base + 'model/game/ExpansionState.ets');
  for (const id of ['tanks', 'survival']) {
    const m = new ExpansionModel(f.rng(9)); m.start(id, 0); m.activate();
    const hp = m.state.data[0];
    const enemy = new ExpansionPiece(); enemy.id = m.state.serial++; enemy.kind = 33;
    enemy.x = 20; enemy.y = 435; enemy.r = 15; enemy.w = 2; enemy.age = 5;
    m.state.pieces[0].x = 320; m.state.pieces[0].y = 100;
    m.state.pieces.push(enemy);
    m.step(0.008);
    assert.equal(m.state.data[0], hp, `${id} enemy at y=435 must not remotely hurt player`);
  }
  const m = new ExpansionModel(f.rng(9)); m.start('shooter', 0); m.activate();
  m.state.cursor = m.state.goal; m.state.moves = 0;
  const enemy = new ExpansionPiece(); enemy.id = m.state.serial++; enemy.kind = 33;
  enemy.x = m.state.pieces[0].x; enemy.y = m.state.pieces[0].y; enemy.r = 15; enemy.w = 2;
  m.state.pieces.push(enemy);
  m.step(0.008);
  assert.equal(m.state.moves, 0, 'collision must not increment kill count');
  assert.equal(m.state.outcome, 2, 'zero-kill wave end must lose, not win');
});

test('fruitslice launches fruits into upper half, watersort pours contiguous units, xiangqi perpetual check loses', () => {
  const f = fixture(), { ExpansionModel } = f.rules('Expansion');
  const fruit = new ExpansionModel(f.rng(2)); fruit.start('fruitslice', 1); fruit.activate();
  let minY = 460;
  for (let i = 0; i < 400; i++) {
    fruit.step(0.008);
    for (const p of fruit.state.pieces) { if (p.y < minY) minY = p.y; }
  }
  assert.ok(minY < 220, `fruit must reach upper arena, got minY=${minY}`);

  const water = new ExpansionModel(f.rng(1)); water.start('watersort', 0);
  const empty = water.state.cols - 1;
  water.state.board = [1, 1, 2, 2,  0, 0, 0, 0,  0, 0, 0, 0,  0, 0, 0, 0,  0, 0, 0, 0];
  water.tap(0); water.tap(empty);
  assert.equal(water.puzzle.height(water.state, empty), 2, 'should pour both matching top units');
  assert.equal(water.puzzle.height(water.state, 0), 2);
  water.tap(0); water.tap(1);
  assert.equal(water.puzzle.height(water.state, 1), 2);

  const xq = new ExpansionModel(f.rng(1)); xq.start('xiangqi', 1);
  xq.state.board.fill(0);
  xq.state.board[4] = 11;   // black general
  xq.state.board[85] = 1;   // red general
  xq.state.board[40] = 5;   // red rook checking black general on file 4
  xq.state.cursor = 1;      // black to move (red just moved & checked)
  const h = xq.chess.hash(xq.state);
  xq.state.target = [h, h];
  xq.chess.finish(xq.state);
  assert.equal(xq.state.outcome, 2, 'red perpetual check must lose for red');
  assert.equal(xq.state.data[8], 0, 'perpetual check must not be a draw');
});

test('MemoryCardViewModel settles pending flipTimer on onAppHidden and requestBack', () => {
  const f = fixture(), vm = f.vm('MemoryCardViewModel', f.rng(1));
  vm.startGame(); vm.flipCard(0); vm.flipCard(1);
  assert.equal(f.clock.count(), 1);
  vm.onAppHidden();
  assert.equal(f.clock.count(), 0);
  assert.equal(vm.flippedIdxs.length, 0);
  assert.equal(vm.locked, false);
  vm.flipCard(2); vm.flipCard(3);
  assert.equal(f.clock.count(), 1);
  assert.equal(vm.requestBack(), true);
  assert.equal(f.clock.count(), 0);
  assert.equal(vm.flippedIdxs.length, 0);
  vm.dispose();
});

test('HarmonyMotion.vp converts px values via px2vp and falls back safely', () => {
  const f = fixture();
  const { HarmonyMotion } = f.load(base + 'common/HarmonyMotion.ets');
  const ctx = {
    getHostContext() { return { resourceManager: { getNumber() { return 48; } } }; },
    px2vp(px) { return px / 3; }
  };
  assert.equal(HarmonyMotion.vp(ctx, { id: 1 }, 9), 16);
  const broken = { getHostContext() { return { resourceManager: { getNumber() { throw new Error('missing'); } } }; }, px2vp(px) { return px; } };
  assert.equal(HarmonyMotion.vp(broken, { id: 1 }, 9), 9);
});

test('universal local auto-save works across classic, collection, and large expansion games; excludes reaction', () => {
  const f = fixture(), data = f.data(); data.init({});
  const cases = [
    ['snake', () => { const vm = f.vm('SnakeViewModel', f.rng(1)); vm.newGame(); vm.turnRight(); vm.stepOnce(); return vm; }, () => f.vm('SnakeViewModel', f.rng(2))],
    ['tetris', () => { const vm = f.vm('TetrisViewModel', f.rng(1)); vm.newGame(); vm.moveLeft(); return vm; }, () => f.vm('TetrisViewModel', f.rng(2))],
    ['minesweeper', () => { const vm = f.vm('MinesweeperViewModel', f.rng(1)); vm.newGame(); vm.toggleFlag(0, 0); return vm; }, () => f.vm('MinesweeperViewModel', f.rng(2))],
    ['klotski', () => {
      const vm = f.vm('KlotskiViewModel', f.rng(1)); vm.startGame();
      outer: for (const b of vm.blocks) {
        for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]]) {
          if (vm.rules.canMove(vm.blocks, vm.grid, b.id, dx, dy)) {
            vm.selectBlockAt(b.y, b.x);
            vm.moveBlock(dx, dy);
            break outer;
          }
        }
      }
      assert.ok(vm.stepCount > 0, 'klotski should make a legal move');
      return vm;
    }, () => f.vm('KlotskiViewModel', f.rng(2))],
    ['lights', () => { const vm = f.vm('CollectionViewModel'); vm.init('lights'); vm.startGame(); vm.tap(0); return vm; }, () => { const vm = f.vm('CollectionViewModel'); vm.init('lights'); return vm; }],
    ['spider', () => { const vm = f.vm('ExpansionViewModel'); vm.init('spider'); vm.startGame(); vm.tap(900); assert.ok(vm.exportContinuation().length > 8192); return vm; }, () => { const vm = f.vm('ExpansionViewModel'); vm.init('spider'); return vm; }],
    ['xiangqi', () => { const vm = f.vm('ExpansionViewModel'); vm.init('xiangqi'); vm.startGame(); vm.tap(54); vm.tap(45); return vm; }, () => { const vm = f.vm('ExpansionViewModel'); vm.init('xiangqi'); return vm; }],
    ['watersort', () => { const vm = f.vm('ExpansionViewModel'); vm.init('watersort'); vm.startGame(); vm.tap(vm.state.target[0]); vm.tap(vm.state.target[1]); assert.ok(vm.state.moves > 0, 'watersort should make a legal pour'); return vm; }, () => { const vm = f.vm('ExpansionViewModel'); vm.init('watersort'); return vm; }],
    ['sokoban', () => { const vm = f.vm('ExpansionViewModel'); vm.init('sokoban'); vm.startGame(); vm.tap(0); vm.tap(1); vm.tap(2); vm.tap(3); return vm; }, () => { const vm = f.vm('ExpansionViewModel'); vm.init('sokoban'); return vm; }]
  ];
  for (const [id, make, reopen] of cases) {
    const vm = make();
    vm.onAppHidden();
    const saved = data.getSavedGame(id);
    assert.ok(saved.length > 0, `${id} should persist local save`);
    vm.dispose();
    const next = reopen();
    assert.equal(next.offerSavedGame(), true, `${id} should offer saved game`);
    assert.equal(next.resumePending, true, `${id} resumePending must block`);
    assert.equal(next.requestBack(), false, `${id} leaving prompt preserves save`);
    next.continueSavedGame();
    assert.equal(next.resumePending, false);
    next.dispose();
  }
  const rx = f.vm('CollectionViewModel'); rx.init('reaction'); rx.startGame(); rx.tap(0); rx.onAppHidden(); rx.dispose();
  assert.equal(data.getSavedGame('reaction'), '', 'reaction must never save locally');

  const ids = data.getSavedGameIds();
  assert.ok(ids.includes('spider') && ids.includes('snake'));
  data.clearPlayData();
  assert.deepEqual(data.getSavedGameIds(), []);
  assert.equal(data.getSavedGame('spider'), '');
});

test('en_US strings have zero CJK characters and all three locales share identical key sets', () => {
  const cjk = /[\u4e00-\u9fff]/;
  const appEn = JSON.parse(fs.readFileSync(path.join(root, 'AppScope/resources/en_US/element/string.json'), 'utf8')).string;
  for (const item of appEn) assert.ok(!cjk.test(item.value), `AppScope en_US CJK in ${item.name}: ${item.value}`);
  const sets = {};
  for (const loc of ['base', 'zh_CN', 'en_US']) {
    const entries = JSON.parse(fs.readFileSync(path.join(root, `entry/src/main/resources/${loc}/element/string.json`), 'utf8')).string;
    sets[loc] = new Set(entries.map(e => e.name));
    if (loc === 'en_US') {
      for (const item of entries) {
        assert.ok(!cjk.test(item.value), `entry en_US CJK in ${item.name}: ${item.value}`);
        assert.ok(!/Little Games|LittleGames/.test(item.value), `entry en_US old brand in ${item.name}: ${item.value}`);
      }
    }
  }
  assert.deepEqual([...sets.base].sort(), [...sets.zh_CN].sort());
  assert.deepEqual([...sets.base].sort(), [...sets.en_US].sort());
});

(async () => {
  let failed = 0;
  for (const entry of tests) {
    try { await entry.run(); console.log('PASS ' + entry.name); }
    catch (error) { failed++; console.error('FAIL ' + entry.name + '\n' + error.stack); }
  }
  console.log(`${tests.length - failed}/${tests.length} phase 1 audit fix checks passed.`);
  process.exitCode = failed ? 1 : 0;
})();
