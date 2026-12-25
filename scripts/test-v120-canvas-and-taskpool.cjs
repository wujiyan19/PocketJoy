const assert = require('node:assert/strict');
const fs = require('node:fs');
const { fixture } = require('./test-performance.cjs');

const tests = [];
const test = (name, run) => tests.push({ name, run });

test('Untangle crossingEdges flags crossings accurately and clears when untangled', () => {
  const f = fixture();
  const { ExpansionModel } = f.rules('Expansion');
  const m = new ExpansionModel(f.rng(7));
  m.start('untangle', 1);
  assert.ok(m.sorting.crossingEdges(m.state).length > 0);
  const s = m.state;
  for (let i = 0; i < s.cols; i++) {
    s.pieces[i].x = s.target[i * 2];
    s.pieces[i].y = s.target[i * 2 + 1];
  }
  assert.equal(m.sorting.crossingEdges(s).length, 0);
});

test('Nonogram bitmask deduction matches brute-force logic across 4x4, 5x5, and 6x6 boards', () => {
  const f = fixture();
  const { isDeducibleNonogram, generateNonogramTarget } = f.load('entry/src/main/ets/model/game/CollectionModel.ets');
  const { generateNonogramTask } = f.load('entry/src/main/ets/model/game/CollectionTask.ets');

  function lineClue(values) {
    const groups = [];
    let run = 0;
    for (let i = 0; i <= values.length; i++) {
      if (i < values.length && values[i] === 1) run++;
      else if (run > 0) { groups.push(run); run = 0; }
    }
    return groups.length ? groups.join(' ') : '0';
  }
  function bruteDeducible(target, cols) {
    const known = new Array(cols * cols).fill(-1);
    for (let pass = 0; pass < cols * cols; pass++) {
      let changed = false;
      for (let axis = 0; axis < 2; axis++) {
        for (let line = 0; line < cols; line++) {
          const tLine = Array.from({ length: cols }, (_, i) => target[axis ? i * cols + line : line * cols + i]);
          const tc = lineClue(tLine);
          const cands = [];
          for (let mask = 0; mask < (1 << cols); mask++) {
            const bits = Array.from({ length: cols }, (_, i) => (mask >> i) & 1);
            let ok = true;
            for (let i = 0; i < cols; i++) {
              const at = axis ? i * cols + line : line * cols + i;
              if (known[at] >= 0 && known[at] !== bits[i]) ok = false;
            }
            if (ok && lineClue(bits) === tc) cands.push(bits);
          }
          if (!cands.length) return false;
          for (let i = 0; i < cols; i++) {
            const at = axis ? i * cols + line : line * cols + i;
            if (known[at] < 0 && cands.every(b => b[i] === cands[0][i])) {
              known[at] = cands[0][i]; changed = true;
            }
          }
        }
      }
      if (known.every(v => v >= 0)) return true;
      if (!changed) return false;
    }
    return false;
  }

  const rng = f.rng(42);
  for (const cols of [4, 5, 6]) {
    for (let sample = 0; sample < 20; sample++) {
      const target = Array.from({ length: cols * cols }, () => rng.next() < 0.6 ? 1 : 0);
      assert.equal(isDeducibleNonogram(target, cols), bruteDeducible(target, cols));
    }
  }
  for (let level = 0; level <= 2; level++) {
    const t = generateNonogramTask(level, 100 + level);
    assert.equal(t.length, (4 + level) * (4 + level));
    assert.equal(isDeducibleNonogram(t, 4 + level), true);
    assert.deepEqual(t, generateNonogramTarget(level, 100 + level));
  }
});

test('CollectionViewModel startGameAsync offloads nonogram, discards stale tasks, and falls back on error', async () => {
  const f = fixture();
  f.data().init({});
  const vm = f.vm('CollectionViewModel');
  vm.init('nonogram');
  vm.difficulty = 'hard';
  const p1 = vm.startGameAsync();
  assert.equal(vm.isGenerating, true);
  assert.equal(f.tasks.length, 1);
  const first = f.tasks[0];

  // Switch difficulty before first task finishes -> first task must be cancelled and ignored.
  vm.difficulty = 'easy';
  const p2 = vm.startGameAsync();
  assert.equal(first.task.cancelled, true);
  const second = f.tasks[1];
  const easyTarget = second.task.callback(...second.task.args);
  second.resolve(easyTarget);
  await p2;
  assert.equal(vm.state.cols, 4);
  assert.equal(vm.isGenerating, false);

  first.resolve(first.task.callback(...first.task.args));
  await p1;
  assert.equal(vm.state.cols, 4, 'stale hard task must not overwrite easy game');

  // Task rejection falls back cleanly to sync generation.
  const p3 = vm.startGameAsync();
  f.tasks[2].reject(new Error('worker failure'));
  await p3;
  assert.equal(vm.isGenerating, false);
  assert.equal(vm.state.id, 'nonogram');
  assert.equal(vm.state.cols, 4);
  vm.dispose();
});

test('ScrewOut uses snapshotExpansion and Mahjong fast occupancy grid produces valid solvable boards', () => {
  const src = fs.readFileSync('entry/src/main/ets/model/game/ExpansionScrews.ets', 'utf8');
  assert.equal(src.includes('JSON.parse(JSON.stringify'), false);
  assert.equal(src.includes('snapshotExpansion'), true);

  const f = fixture();
  const { ExpansionModel } = f.rules('Expansion');
  for (let seed = 1; seed <= 20; seed++) {
    const m = new ExpansionModel(f.rng(seed));
    m.start('screwout', 2);
    assert.equal(m.valid(m.state), true);
  }
  for (let seed = 1; seed <= 30; seed++) {
    const m = new ExpansionModel(f.rng(seed));
    m.start('mahjongsolitaire', seed % 3);
    assert.equal(m.valid(m.state), true);
    assert.equal(m.state.target.length, m.state.pieces.length);
  }
});

test('Chess and Xiangqi hard AI offloads to taskpool, cancels stale tasks, and falls back on error', async () => {
  for (const id of ['chess', 'xiangqi']) {
    const f = fixture();
    f.data().init({});
    const vm = f.vm('ExpansionViewModel');
    vm.init(id);
    vm.useTaskpoolForAi = true;
    vm.difficulty = 'hard';
    vm.startGame();
    if (id === 'chess') { vm.tap(52); vm.tap(36); }
    else { vm.tap(54); vm.tap(45); }
    vm.finishChessAnimation(vm.chessAnimationSerial);
    f.clock.advance(500);
    assert.equal(f.tasks.length, 1, `${id} hard AI enqueues taskpool job`);
    const job = f.tasks[0];
    const move = job.task.callback(...job.task.args);
    assert.equal(move.length, 2);
    job.resolve(move);
    await Promise.resolve();
    await Promise.resolve();
    assert.equal(vm.state.moves, 2);
    assert.equal(vm.computerThinking, false);
    assert.equal(vm.model.valid(vm.state), true);
    vm.finishChessAnimation(vm.chessAnimationSerial);

    // Undo cancels pending async AI task and ignores late resolution.
    // Note: undo restores the pre-move state where the human piece may still be selected.
    const humanFrom = id === 'chess' ? 52 : 54;
    const humanTo = id === 'chess' ? 36 : 45;
    vm.undo();
    vm.finishChessAnimation(vm.chessAnimationSerial);
    if (vm.state.selected !== humanFrom) { vm.tap(humanFrom); }
    vm.tap(humanTo);
    assert.equal(vm.computerThinking, true, `${id} turn 2 hands off to computer (moves=${vm.state.moves}, cursor=${vm.state.cursor})`);
    vm.finishChessAnimation(vm.chessAnimationSerial);
    f.clock.advance(500);
    assert.equal(f.tasks.length, 2, `${id} second task enqueued (len=${f.tasks.length})`);
    const stale = f.tasks[1];
    vm.undo();
    assert.equal(stale.task.cancelled, true);
    const snapshot = JSON.stringify(vm.state);
    stale.resolve(stale.task.callback(...stale.task.args));
    await Promise.resolve();
    await Promise.resolve();
    assert.equal(JSON.stringify(vm.state), snapshot, 'cancelled AI move must not apply');

    // Rejection falls back gracefully to sync AI move.
    if (vm.state.selected !== humanFrom) { vm.tap(humanFrom); }
    vm.tap(humanTo);
    vm.finishChessAnimation(vm.chessAnimationSerial);
    f.clock.advance(500);
    f.tasks[2].reject(new Error('ai worker error'));
    await Promise.resolve();
    await Promise.resolve();
    assert.equal(vm.state.moves, 2, 'fallback sync AI commits legal move');
    vm.dispose();
  }
});

test('ScrewOut hard startGameAsync offloads seed search and cancels stale jobs on restart', async () => {
  const f = fixture();
  f.data().init({});
  const vm = f.vm('ExpansionViewModel');
  vm.init('screwout');
  vm.difficulty = 'hard';
  const p1 = vm.startGameAsync();
  assert.equal(vm.isGenerating, true);
  assert.equal(f.tasks.length, 1);
  const first = f.tasks[0];
  const p2 = vm.startGameAsync();
  assert.equal(first.task.cancelled, true);
  const second = f.tasks[1];
  const seed = second.task.callback(...second.task.args);
  second.resolve(seed);
  await p2;
  assert.equal(vm.isGenerating, false);
  assert.equal(vm.model.valid(vm.state), true);
  first.resolve(14);
  await p1;
  vm.dispose();
});

test('All migrated Canvas components use API 24-safe PixelMap pipeline and never ImageBitmap', () => {
  const files = [
    'entry/src/main/ets/common/CanvasSpriteCache.ets',
    'entry/src/main/ets/components/ToyDriftStage.ets',
    'entry/src/main/ets/pages/collection/ExpansionSortingBoard.ets',
    'entry/src/main/ets/pages/collection/ExpansionWorldBoard.ets',
    'entry/src/main/ets/components/ExpansionArenaCanvas.ets'
  ];
  for (const file of files) {
    const content = fs.readFileSync(file, 'utf8');
    assert.equal(content.includes('new ImageBitmap('), false, `${file} must not use API 26 ImageBitmap(Resource)`);
    assert.equal(
      content.includes('CanvasRenderingContext2D') || content.includes('createPixelMapSync'),
      true,
      `${file} uses API 24 Canvas/PixelMap pipeline`
    );
  }
});

(async () => {
  let failed = 0;
  for (const entry of tests) {
    try { await entry.run(); console.log('PASS ' + entry.name); }
    catch (err) { failed++; console.error('FAIL ' + entry.name + '\n' + err.stack); }
  }
  console.log(`${tests.length - failed}/${tests.length} v1.2.0 canvas & taskpool checks passed.`);
  process.exitCode = failed ? 1 : 0;
})();
