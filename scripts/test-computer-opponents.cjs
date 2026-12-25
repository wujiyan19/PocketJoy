/* Human/computer integration with the same controlled native services and clock
 * as the existing ViewModel regressions. Native ArkTS compilation is separate. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { fixture, Frames } = require('./test-performance.cjs');
const ids = ['xiangqi', 'chess'];
const difficulties = ['easy', 'normal', 'hard'];
const tests = [];
const test = (name, run) => tests.push({ name, run });
const snapshot = vm => JSON.stringify(vm.state);

function game(id, level = 1, seed = 19) {
  const f = fixture(), frames = new Frames(), vm = f.vm('ExpansionViewModel');
  vm.init(id, frames);
  vm.model = new (f.rules('Expansion').ExpansionModel)(f.rng(seed));
  vm.model.deferComputerTurns = true;
  vm.difficulty = difficulties[level]; vm.startGame();
  assert.equal(vm.hasComputerOpponent(), true);
  assert.equal(vm.computerThinking, false);
  return { f, vm, frames };
}

function humanTurn(vm) {
  if (vm.state.id === 'chess') { vm.tap(52); vm.tap(36); }
  else { vm.tap(54); vm.tap(45); }
  assert.equal(vm.computerThinking, true, `${vm.state.id} hands the turn to a computer`);
  // The rendered board acknowledges landing before the opponent delay starts.
  vm.finishChessAnimation(vm.chessAnimationSerial);
}

function computerRound(f, vm) {
  let steps = 0;
  while (vm.computerThinking && steps++ < 100) {
    f.clock.advance(500); assert.equal(vm.model.valid(vm.state), true);
  }
  assert(steps < 100, 'computer eventually returns control or finishes');
  assert.equal(f.clock.count(), 0);
}

for (const id of ids) {
  for (let level = 0; level < 3; level++) {
    test(`${id}/${difficulties[level]}: each computer action waits and owns one timer`, () => {
      const { f, vm, frames } = game(id, level);
      humanTurn(vm);
      assert.equal(vm.state.level, level); assert(vm.computerPlayer >= 2);
      assert.equal(f.clock.count(), 1); assert.equal(frames.running, false);
      const waiting = snapshot(vm), moves = vm.state.moves;
      vm.tap(900); vm.tap(0); vm.choose(0); vm.action(); vm.activate();
      assert.equal(snapshot(vm), waiting);
      vm.onAppShown(); vm.onAppShown(); assert.equal(f.clock.count(), 1);
      f.clock.advance(499); assert.equal(snapshot(vm), waiting);
      f.clock.advance(1); assert.notEqual(snapshot(vm), waiting);
      assert(vm.state.moves - moves <= 1, 'one scheduled decision, including a pass');
      assert.equal(vm.model.valid(vm.state), true);
      assert.equal(f.clock.count(), vm.computerThinking ? 1 : 0);
      computerRound(f, vm); vm.dispose();
    });
  }

  test(`${id}: pause, background and exit confirmation suspend and resume once`, () => {
    for (const mode of ['pause', 'background', 'exit']) {
      const { f, vm } = game(id); humanTurn(vm); f.clock.advance(200);
      const waiting = snapshot(vm);
      if (mode === 'pause') vm.togglePause();
      else if (mode === 'background') vm.onAppHidden();
      else assert.equal(vm.requestBack(), true);
      assert.equal(f.clock.count(), 0); f.clock.advance(5000);
      assert.equal(snapshot(vm), waiting);
      vm.onAppShown(); vm.onAppShown();
      assert.equal(f.clock.count(), mode === 'background' ? 1 : 0);
      if (mode === 'pause') vm.togglePause();
      else if (mode === 'exit') vm.dismissExitConfirm();
      assert.equal(f.clock.count(), 1);
      f.clock.advance(499); assert.equal(snapshot(vm), waiting);
      f.clock.advance(1); assert.notEqual(snapshot(vm), waiting);
      vm.dispose(); const disposed = snapshot(vm); assert.equal(f.clock.count(), 0);
      f.clock.advance(5000); assert.equal(snapshot(vm), disposed);
    }
  });

  test(`${id}: undo, restart and difficulty changes cancel stale replies`, () => {
    const { f, vm } = game(id); humanTurn(vm);
    vm.undo(); assert.equal(vm.computerThinking, false); assert.equal(f.clock.count(), 0);
    const undone = snapshot(vm); f.clock.advance(1000); assert.equal(snapshot(vm), undone);
    vm.startGame(); humanTurn(vm); computerRound(f, vm);
    vm.undo(); assert.equal(vm.computerThinking, false); assert.equal(f.clock.count(), 0);
    const undoneRound = snapshot(vm); f.clock.advance(1000); assert.equal(snapshot(vm), undoneRound);
    vm.startGame(); humanTurn(vm); vm.startGame();
    assert.equal(vm.computerThinking, false); assert.equal(f.clock.count(), 0);
    const restarted = snapshot(vm); f.clock.advance(1000); assert.equal(snapshot(vm), restarted);
    humanTurn(vm); vm.changeDifficulty('hard');
    assert.equal(vm.state.level, 2); assert.equal(vm.computerThinking, false);
    const changed = snapshot(vm); f.clock.advance(1000); assert.equal(snapshot(vm), changed);
    vm.dispose();
  });

  test(`${id}: continuation restores pending replies without serializing timers`, () => {
    for (const paused of [false, true]) {
      const source = game(id, 2), target = game(id, 0, 8);
      humanTurn(source.vm); if (paused) source.vm.togglePause();
      const payload = source.vm.exportContinuation(), expected = snapshot(source.vm);
      assert.equal(target.vm.importContinuation(payload), true);
      assert.equal(snapshot(target.vm), expected); assert.equal(target.vm.difficulty, 'hard');
      assert.equal(target.vm.computerThinking, true); assert.equal(target.vm.canUndo, false);
      assert.equal(target.f.clock.count(), paused ? 0 : 1);
      target.vm.onAppShown(); target.vm.onAppShown();
      assert.equal(target.f.clock.count(), paused ? 0 : 1);
      if (paused) {
        target.f.clock.advance(5000); assert.equal(snapshot(target.vm), expected);
        target.vm.togglePause(); assert.equal(target.f.clock.count(), 1);
      }
      target.f.clock.advance(499); assert.equal(snapshot(target.vm), expected);
      target.f.clock.advance(1); assert.notEqual(snapshot(target.vm), expected);
      computerRound(target.f, target.vm); source.vm.dispose(); target.vm.dispose();
    }
  });

  test(`${id}: rejected continuation keeps the current pending reply`, () => {
    const { f, vm } = game(id); humanTurn(vm);
    const waiting = vm.exportContinuation(), malformed = JSON.parse(waiting);
    malformed.state.level = 3;
    for (const payload of ['null', '{}', '{bad', JSON.stringify(malformed)]) {
      assert.equal(vm.importContinuation(payload), false);
      assert.equal(vm.exportContinuation(), waiting); assert.equal(f.clock.count(), 1);
    }
    f.clock.advance(500); assert.notEqual(vm.exportContinuation(), waiting); vm.dispose();
  });

  test(`${id}: a new continuation target created in the background waits for foreground`, () => {
    const source = game(id), target = game(id);
    humanTurn(source.vm);
    const bus = target.f.load('entry/src/main/ets/common/GameLifecycleBus.ets').GameLifecycleBus;
    bus.notifyHidden(); bus.attach(target.vm);
    assert.equal(target.vm.importContinuation(source.vm.exportContinuation()), true);
    const waiting = snapshot(target.vm);
    assert.equal(target.vm.computerThinking, true); assert.equal(target.f.clock.count(), 0);
    target.vm.onAppShown(); target.f.clock.advance(5000);
    assert.equal(snapshot(target.vm), waiting); assert.equal(target.f.clock.count(), 0);
    bus.notifyShown(); bus.notifyShown();
    target.f.clock.advance(499); assert.equal(snapshot(target.vm), waiting);
    target.f.clock.advance(1); assert.notEqual(snapshot(target.vm), waiting);
    bus.detach(target.vm); target.vm.dispose(); source.vm.dispose();
    assert.equal(target.f.clock.count(), 0);
  });
}

test('The chess identities and turn messages have complete localized resources', () => {
  const root = path.resolve(__dirname, '..');
  const panel = fs.readFileSync(path.join(root, 'entry/src/main/ets/components/ComputerOpponentPanel.ets'), 'utf8');
  const page = fs.readFileSync(path.join(root, 'entry/src/main/ets/pages/collection/ExpansionPage.ets'), 'utf8');
  const names = [...panel.matchAll(/app\.string\.(computer_\w+)/g)].map(match => match[1]);
  assert(page.includes('ComputerOpponentPanel({')); assert(page.includes('vm.hasComputerOpponent()'));
  assert.equal(panel.includes("id('computer-turn-status')"), true);
  for (const locale of ['base', 'zh_CN', 'en_US']) {
    const entries = JSON.parse(fs.readFileSync(path.join(root, `entry/src/main/resources/${locale}/element/string.json`))).string;
    const strings = new Map(entries.map(entry => [entry.name, entry.value]));
    assert.equal(strings.size, entries.length, `${locale} has unique string names`);
    for (const name of names) assert(strings.get(name)?.length, `${locale}:${name}`);
    for (const id of ids) assert(strings.get(`computer_${id}`)?.length, `${locale}:${id}`);
    assert(strings.get('computer_thinking').includes('%d'), `${locale}:computer_thinking retains seat placeholders`);
  }
});

test('Card solitaire games do not schedule computer opponents', () => {
  for (const id of ['spider', 'freecell', 'solitaire']) {
    const f = fixture(), vm = f.vm('ExpansionViewModel'); vm.init(id); vm.startGame();
    assert.equal(vm.hasComputerOpponent(), false); assert.equal(vm.computerThinking, false);
    assert.equal(f.clock.count(), 0); vm.dispose();
  }
});

let failed = 0;
for (const entry of tests) {
  try { entry.run(); }
  catch (error) { failed++; console.error(`FAIL ${entry.name}\n${error.stack}`); }
}
console.log(`${tests.length - failed}/${tests.length} computer opponent integration checks passed.`);
process.exitCode = failed ? 1 : 0;
