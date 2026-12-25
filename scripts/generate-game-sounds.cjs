/* Original, deterministic synthesis. No downloaded audio or runtime dependencies. */
const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');
const { fixture } = require('./test-performance.cjs');
const root = path.resolve(__dirname, '..');
const output = path.join(root, 'entry/src/main/resources/rawfile/sounds');
const sampleRate = 22050;
const families = {
  wood: 'tictactoe gomoku reversi fourline nim hanoi peg xiangqi chess ludo dots klotski',
  tile: '2048 tetris minesweeper slidepuzzle blockfit tilestack screwout parkingjam sokoban pipes picturepuzzle',
  pop: 'snake match3 bubbleshooter fruitmerge linktiles mahjongsolitaire groupclear slotpair buscolor yarn arrowclear blackhole fisheat',
  paper: 'memorycard solitaire spider freecell doudizhu guandan mahjong',
  water: 'watersort fishing sand',
  jump: 'jumpjump runner platformer grapple flappy rollingball hillclimb drift',
  hit: 'whackmole brickbreaker fruitslice basketball billiards penalty pingpong bowling golf airhockey tug',
  laser: 'shooter tanks fortress survival roomdefense backpack',
  bell: 'sudoku guessnumber lights flood maze nonogram arithmetic compare sequence binary targetsum schulte memorysequence missing reaction differences characters rhythm restaurant untangle onestroke hiddenobjects linerescue idiom wordtower beatjump melody farm decorate'
};
const labels = { wood: '木质落子', tile: '方块滑动', pop: '轻快弹消', paper: '纸牌翻动', water: '流水气泡', jump: '起跳滑行', hit: '柔和击打', laser: '街机射击', bell: '清脆提示' };
const hash = text => {
  let value = 2166136261;
  for (const c of text) { value = Math.imul(value ^ c.charCodeAt(0), 16777619); }
  return value >>> 0;
};
const pitchFor = id => Math.round((0.9 + (hash(id) >>> 0) / 4294967296 * 0.2) * 1000) / 1000;
const rng = seed => () => {
  seed ^= seed << 13; seed ^= seed >>> 17; seed ^= seed << 5;
  return (seed >>> 0) / 4294967296 * 2 - 1;
};
const envelope = (t, duration, decay = 5) => t < 0 || t >= duration ? 0 :
  Math.min(1, t / 0.006) * Math.exp(-decay * t / duration) * Math.min(1, (duration - t) / 0.015);
const sine = (frequency, t) => Math.sin(2 * Math.PI * frequency * t);
const bell = (frequency, t) => sine(frequency, t) + 0.25 * sine(frequency * 2, t) + 0.12 * sine(frequency * 3, t);
function synth(family, event, seed) {
  const reward = event === 'reward';
  const duration = reward ? 0.30 : family === 'water' ? 0.20 : family === 'paper' ? 0.13 : 0.15;
  const samples = new Float64Array(Math.round(sampleRate * duration));
  const random = rng(seed || 1);
  const pitch = 0.9 + (seed >>> 0) / 4294967296 * 0.2;
  let lowNoise = 0;
  for (let i = 0; i < samples.length; i++) {
    const t = i / sampleRate, n = random(); lowNoise += 0.12 * (n - lowNoise);
    let sound = 0;
    if (reward) {
      const start = Math.floor(t / 0.075) * 0.075, local = t - start;
      const frequency = [523.25, 659.25, 783.99, 1046.5][Math.min(3, Math.floor(t / 0.075))] * pitch;
      sound = 0.35 * bell(frequency, local) * envelope(local, 0.09, 2.2);
      if (family === 'pop' || family === 'water') { sound += 0.18 * sine((500 + t * 1500) * pitch, t) * envelope(t, duration); }
    } else if (family === 'wood') {
      sound = (0.52 * sine(330 * pitch, t) + 0.26 * sine(920 * pitch, t) + 0.18 * lowNoise) * envelope(t, duration, 9);
    } else if (family === 'tile') {
      sound = (0.45 * sine(245 * pitch, t) + 0.2 * sine(610 * pitch, t) + 0.16 * lowNoise) * envelope(t, duration, 6);
    } else if (family === 'pop') {
      sound = (0.54 * sine((950 * t - 2350 * t * t) * pitch, 1) + 0.1 * lowNoise) * envelope(t, duration, 6);
    } else if (family === 'paper') {
      sound = (0.66 * lowNoise + 0.12 * sine(540 * pitch, t)) * envelope(t, duration, 4);
    } else if (family === 'water') {
      sound = (0.34 * sine((420 * t + 1700 * t * t) * pitch, 1) + 0.4 * lowNoise) * envelope(t, duration, 3.5);
    } else if (family === 'jump') {
      sound = (0.45 * sine((280 * t + 1200 * t * t) * pitch, 1) + 0.09 * lowNoise) * envelope(t, duration, 2.7);
    } else if (family === 'hit') {
      sound = (0.52 * sine(175 * pitch, t) + 0.27 * lowNoise + 0.13 * sine(740 * pitch, t)) * envelope(t, duration, 8);
    } else if (family === 'laser') {
      sound = (0.38 * sine((1100 * t - 3000 * t * t) * pitch, 1) + 0.15 * lowNoise) * envelope(t, duration, 4.5);
    } else { sound = 0.37 * bell(660 * pitch, t) * envelope(t, duration, 4.5); }
    samples[i] = sound * Math.min(1, (duration - t) / 0.015);
  }
  return samples;
}
function cue(event) {
  const notes = event === 'win' ? [523.25, 659.25, 783.99, 1046.5] : event === 'lose' ? [392, 329.63, 261.63] : event === 'draw' ? [440, 523.25] : [220, 207.65];
  const step = event === 'error' ? 0.065 : 0.12;
  const duration = notes.length * step + 0.12;
  return Float64Array.from({ length: Math.round(sampleRate * duration) }, (_, i) => {
    const t = i / sampleRate;
    return notes.reduce((sum, note, j) => sum + 0.34 * bell(note, t - j * step) * envelope(t - j * step, step + 0.12, 3.5), 0);
  });
}
function writeWav(file, samples) {
  const data = Buffer.alloc(44 + samples.length * 2);
  data.write('RIFF'); data.writeUInt32LE(data.length - 8, 4); data.write('WAVEfmt ', 8);
  data.writeUInt32LE(16, 16); data.writeUInt16LE(1, 20); data.writeUInt16LE(1, 22);
  data.writeUInt32LE(sampleRate, 24); data.writeUInt32LE(sampleRate * 2, 28);
  data.writeUInt16LE(2, 32); data.writeUInt16LE(16, 34); data.write('data', 36); data.writeUInt32LE(samples.length * 2, 40);
  let peak = 0;
  for (const sample of samples) { peak = Math.max(peak, Math.abs(sample)); }
  const gain = peak > 0.65 ? 0.65 / peak : 1;
  for (let i = 0; i < samples.length; i++) { data.writeInt16LE(Math.round(samples[i] * gain * 32767), 44 + i * 2); }
  fs.writeFileSync(file, data);
  return { path: 'sounds/' + path.basename(file), durationMs: Math.round(samples.length / sampleRate * 1000), bytes: data.length, sha256: crypto.createHash('sha256').update(data).digest('hex') };
}
function generate() {
  const project = fixture();
  const ids = project.data().getAllGames().map(game => game.id);
  const { modesForGame } = project.load('entry/src/main/ets/common/GameModes.ets');
  const soundIds = ids.flatMap(modesForGame);
  const profiles = new Map(Object.entries(families).flatMap(([family, games]) => games.split(' ').map(id => [id, family])));
  if (soundIds.length !== new Set(soundIds).size || soundIds.some(id => !profiles.has(id))) {
    throw new Error('Every published game mode must have a sound profile.');
  }
  fs.mkdirSync(output, { recursive: true });
  const keepFiles = new Set();
  const familyEntries = Object.keys(families).map(family => {
    const actionFile = `family_${family}_action.wav`;
    const rewardFile = `family_${family}_reward.wav`;
    keepFiles.add(actionFile); keepFiles.add(rewardFile);
    return {
      family,
      action: writeWav(path.join(output, actionFile), synth(family, 'action', hash('family:' + family))),
      reward: writeWav(path.join(output, rewardFile), synth(family, 'reward', hash('family:' + family + ':reward')))
    };
  });
  const shared = ['error', 'win', 'lose', 'draw'].map(event => {
    const file = `common_${event}.wav`;
    keepFiles.add(file);
    return { event, ...writeWav(path.join(output, file), cue(event)) };
  });
  // Remove obsolete per-game WAVs so the package retains only the 22 shared family/cue assets.
  for (const name of fs.readdirSync(output)) {
    if (!keepFiles.has(name)) { fs.rmSync(path.join(output, name), { force: true }); }
  }
  const games = soundIds.map(id => ({ id, family: profiles.get(id), pitch: pitchFor(id) }));
  fs.mkdirSync(path.join(root, 'docs/audio'), { recursive: true });
  const manifest = { format: 'PCM WAV', sampleRate, channels: 1, bitsPerSample: 16, source: 'Original deterministic synthesis in scripts/generate-game-sounds.cjs', families: familyEntries, shared, games };
  fs.writeFileSync(path.join(root, 'docs/audio/manifest.json'), JSON.stringify(manifest, null, 2) + '\n');
  const totalBytes = familyEntries.reduce((sum, item) => sum + item.action.bytes + item.reward.bytes, shared.reduce((sum, item) => sum + item.bytes, 0));
  const text = `# 游戏音效\n\n当前 ${ids.length} 个公开入口含 ${soundIds.length} 个玩法，共享 **9 类音色家族**（每类 action + reward 共 18 个 WAV）以及错误、胜利、结束、平局 4 个公共提示，总计 **${familyEntries.length * 2 + shared.length} 个 WAV（${totalBytes} bytes）**。旋律记忆另外使用 4 个音符。\n\n资源由本项目脚本原创合成，无外部音频下载。WAV 为 22.05 kHz / 16 bit / 单声道，带短淡入淡出并限制峰值；随 HAP 打包，离线可用。运行时在 API 26+ 上按玩法哈希音高偏移（\`0.90–1.10\`）与连击阶梯动态调整 \`PlayParameters.pitch\`，同族切换直接复用已加载的 \`SoundPool\`。\n\n生成：\n\n\`\`\`powershell\nnode scripts/generate-game-sounds.cjs\n\`\`\`\n\n| 音色家族 | 说明 | 操作音 | 得分音 |\n| --- | --- | --- | --- |\n`;
  fs.writeFileSync(path.join(root, 'docs/game-sounds.md'), text + familyEntries.map(f => `| ${f.family} | ${labels[f.family]} | ${f.action.path} | ${f.reward.path} |`).join('\n') + '\n');
  console.log(`Generated ${familyEntries.length * 2 + shared.length} WAV resources for ${games.length} modes (${totalBytes} bytes).`);
  return manifest;
}
module.exports = { generate, synth, cue };
if (require.main === module) { generate(); }
