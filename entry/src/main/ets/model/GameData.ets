import { GameCategory, GameInfo } from '../common/GameConstants';
import { classicGames } from './ClassicCatalog';
import { GamePreferences, PrefEntry } from './GamePreferences';
import { GameSnapshotValidator } from './GameSnapshotValidator';
import { collectionGames } from './CollectionCatalog';
import { expansionGames } from './ExpansionCatalog';
import { Context } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GameDifficulty } from '../common/GameDifficulty';
import { GameSound, gameSound } from '../common/GameSound';
import { isGameAvailable, RETIRED_GAME_IDS } from '../common/GameAvailability';
import { modesForGame, gameEntryForMode } from '../common/GameModes';
import { dailyChallengeStreak, isValidDailyDateKey } from '../common/DailyChallenge';

export const GAME_DATA_STORE_NAME: string = 'little_games_data';
const KEY_HIGH_SCORES = 'highScores';
const KEY_MODE_RECORDS: string = 'modeRecordsV1';
const KEY_PLAY_COUNTS = 'playCounts';
const KEY_GAME_STARTS = 'gameStartCounts';
const KEY_PLAY_TIMES = 'playTimesMs';
const KEY_PLAYED_GAMES = 'playedGames';
const KEY_SETTINGS = 'settings';
const KEY_RECENT_GAMES = 'recentGames';
const KEY_LAST_PLAYED_AT = 'lastPlayedAt';
const KEY_SAVED_2048 = 'savedGame2048';
const KEY_SAVED_SUDOKU = 'savedGameSudoku';
const KEY_SAVED_GAMES = 'savedGamesV1';
const KEY_FAVORITE_GAMES = 'favoriteGamesV1';
const KEY_PLAY_DATES = 'playDatesV1';
const KEY_DAILY_CHALLENGES = 'dailyChallengesV1';
const MAX_PLAY_DATES = 60;
const MAX_DAILY_CHALLENGES = 365;
export const MAX_BACKUP_JSON_LENGTH: number = 524288;
const MAX_SAVED_GAME_LENGTH: number = 8192;
const MAX_GENERAL_SAVED_GAME_LENGTH: number = 20000;
/** JavaScript Date 支持的最大 Unix 毫秒时间，避免历史日期格式化失败。 */
const MAX_DATE_TIMESTAMP_MS = 8640000000000000;
const BACKUP_CHESS_IDS: string[] = ['chess', 'xiangqi'];

export function utf8ByteLength(text: string): number {
  let bytes: number = 0;
  for (let i: number = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code <= 0x7f) {
      bytes += 1;
    } else if (code <= 0x7ff) {
      bytes += 2;
    } else if (code >= 0xd800 && code <= 0xdbff) {
      if (i + 1 < text.length) {
        const next: number = text.charCodeAt(i + 1);
        if (next >= 0xdc00 && next <= 0xdfff) {
          bytes += 4;
          i++;
          continue;
        }
      }
      bytes += 3;
    } else {
      bytes += 3;
    }
  }
  return bytes;
}

function isPlainRecord(value: Object | null | undefined): boolean {
  return value !== null && value !== undefined && typeof value === 'object' && !Array.isArray(value);
}

function isValidPlayDateKey(key: string): boolean {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(key)) { return false; }
  const parts: string[] = key.split('-');
  const y: number = Number(parts[0]);
  const m: number = Number(parts[1]);
  const d: number = Number(parts[2]);
  if (!Number.isInteger(y) || !Number.isInteger(m) || !Number.isInteger(d)) { return false; }
  if (y < 1970 || y > 2200 || m < 1 || m > 12 || d < 1 || d > 31) { return false; }
  const check: Date = new Date(y, m - 1, d);
  return check.getFullYear() === y && check.getMonth() === m - 1 && check.getDate() === d;
}

function isValidDailyFeaturedBatch(value: string): boolean {
  if (!/^\d+:\d+$/.test(value)) { return false; }
  const parts: string[] = value.split(':');
  if (parts.length !== 2) { return false; }
  const day: number = Number(parts[0]);
  const batch: number = Number(parts[1]);
  if (!Number.isSafeInteger(day) || day < 0 || day > 100000 ||
    !Number.isSafeInteger(batch) || batch < 0 || batch > 1000000) {
    return false;
  }
  return day.toString() + ':' + batch.toString() === value;
}

export class BackupImportResult {
  ok: boolean;
  errorCode: string;
  importedGames: number;
  importedDailyChallenges: number;
  importedSaves: number;

  constructor(ok: boolean, errorCode: string, importedGames: number, importedDailyChallenges: number, importedSaves: number) {
    this.ok = ok;
    this.errorCode = errorCode;
    this.importedGames = importedGames;
    this.importedDailyChallenges = importedDailyChallenges;
    this.importedSaves = importedSaves;
  }
}

interface BackupPayload {
  version: number;
  app: string;
  exportedAt: number;
  highScores?: Record<string, number>;
  playTimesMs?: Record<string, number>;
  gameStarts?: Record<string, number>;
  modeRecords?: Record<string, number>;
  playedGames?: string[];
  recentGames?: string[];
  lastPlayedAt?: Record<string, number>;
  favorites?: string[];
  playDates?: string[];
  dailyChallenges?: Record<string, number>;
  settings?: Record<string, boolean | string | number>;
  savedGames?: Record<string, string>;
}

/** 完整游玩历史的一项；旧记录未知的最近游玩时间为 0。 */
export class PlayedGameRecord {
  game: GameInfo;
  lastPlayedAt: number;

  constructor(game: GameInfo, lastPlayedAt: number) {
    this.game = game;
    this.lastPlayedAt = lastPlayedAt;
  }
}

/**
 * 游戏数据管理类 - 提供所有游戏的静态信息和运行时数据
 * 最高分 / 累计游玩毫秒通过 Preferences 持久化，应用重启后保留
 */
export class GameDataManager {
  private static persistence: GamePreferences = new GamePreferences((): void => GameDataManager.writeSnapshot());
  private static saved2048: string = '';
  private static savedSudoku: string = '';
  private static savedGames: Record<string, string> = {};
  private static savedGamesDirty: boolean = false;
  private static savedGameRevision: number = 0;
  /** 用户设置（持久化） */
  private static settings: Record<string, boolean | string | number> = {
    'hapticsEnabled': true, 'soundEnabled': true, 'soundVolume': GameSound.DEFAULT_VOLUME, 'themeMode': 'system', 'defaultDifficulty': 'normal',
    'rememberDifficulty': false, 'confirmExitEnabled': true
  };
  /** 最近进入的游戏 ID，按新到旧排列。 */
  private static recentGameIds: string[] = [];
  private static playedGameIds: string[] = [];
  /** 每款游戏最近开局的 Unix 毫秒时间，保留完整历史，不随预览数量截断。 */
  private static lastPlayedAtByGame: Record<string, number> = {};
  /** Only actual new games count; page attachment and save restoration do not. */
  private static gameStarts: Record<string, number> = {};
  private static gameStartsDirty: boolean = false;
  private static modeRecords: Record<string, number> = {};
  private static modeRecordsDirty: boolean = false;
  private static favoriteGameIds: string[] = [];
  private static favoritesDirty: boolean = false;
  private static playDates: string[] = [];
  private static playDatesDirty: boolean = false;
  private static dailyChallenges: Record<string, number> = {};
  private static dailyChallengesDirty: boolean = false;
  private static archivedHighScores: Record<string, number> = {};
  private static archivedPlayTimesMs: Record<string, number> = {};
  /** 仅包含当前上架和合并子模式；撤下玩法的旧战绩保存在 archived* 与 RETIRED_GAME_IDS 白名单中。 */
  private static catalog: GameInfo[] = [
    ...classicGames(),
    ...collectionGames(),
    ...expansionGames()
  ];
  private static games: GameInfo[] = GameDataManager.catalog.filter((game: GameInfo): boolean => isGameAvailable(game.id));

  private static isKnownGameId(id: string): boolean {
    return GameDataManager.catalog.some((entry: GameInfo): boolean => entry.id === id) || RETIRED_GAME_IDS.includes(id);
  }

  private static findCatalogGame(id: string): GameInfo | undefined {
    return GameDataManager.catalog.find((entry: GameInfo): boolean => entry.id === id);
  }

  static init(context: Context): void {
    if (GameDataManager.persistence.open(context, GAME_DATA_STORE_NAME)) { GameDataManager.restore(); }
    gameSound.setEnabled(GameDataManager.getSetting('soundEnabled', true));
    gameSound.setVolume(GameDataManager.getSoundVolume());
  }

  private static restore(): void {
    for (let i: number = 0; i < GameDataManager.catalog.length; i++) {
      GameDataManager.catalog[i].highScore = 0;
      GameDataManager.catalog[i].playTimeMs = 0;
    }
    GameDataManager.archivedHighScores = {};
    GameDataManager.archivedPlayTimesMs = {};
    GameDataManager.settings = {
      'hapticsEnabled': true, 'soundEnabled': true, 'soundVolume': GameSound.DEFAULT_VOLUME, 'themeMode': 'system', 'defaultDifficulty': 'normal',
      'rememberDifficulty': false, 'confirmExitEnabled': true
    };
    GameDataManager.playedGameIds = [];
    GameDataManager.recentGameIds = [];
    GameDataManager.savedGames = {};
    GameDataManager.savedGamesDirty = false;
    GameDataManager.favoriteGameIds = [];
    GameDataManager.favoritesDirty = false;
    GameDataManager.playDates = [];
    GameDataManager.playDatesDirty = false;
    GameDataManager.dailyChallenges = {};
    GameDataManager.dailyChallengesDirty = false;
    GameDataManager.modeRecords = {};
    GameDataManager.modeRecordsDirty = false;
    try {
      const records: Record<string, number> = JSON.parse(GameDataManager.persistence.read(KEY_MODE_RECORDS) || '{}') as Record<string, number>;
      const keys: string[] = Object.keys(records);
      for (let i: number = 0; i < keys.length; i++) {
        const value: number | undefined = records[keys[i]];
        if (typeof value === 'number' && Number.isSafeInteger(value) && value >= 0 && value <= 1000000000) {
          GameDataManager.modeRecords[keys[i]] = value;
        }
      }
    } catch (e) { /* A damaged new record cannot erase the original score maps. */ }
    GameDataManager.saved2048 = GameDataManager.persistence.read(KEY_SAVED_2048);
    GameDataManager.savedSudoku = GameDataManager.persistence.read(KEY_SAVED_SUDOKU);
    const generalSavesJson: string = GameDataManager.persistence.read(KEY_SAVED_GAMES);
    if (generalSavesJson.length > 0) {
      try {
        const parsedSaves: Record<string, string> = JSON.parse(generalSavesJson) as Record<string, string>;
        const saveKeys: string[] = Object.keys(parsedSaves);
        for (let i: number = 0; i < saveKeys.length; i++) {
          const saveId: string = saveKeys[i];
          const payload: string | undefined = parsedSaves[saveId];
          if (saveId !== '2048' && saveId !== 'sudoku' && isGameAvailable(saveId) &&
            typeof payload === 'string' && payload.length > 0 && payload.length <= MAX_GENERAL_SAVED_GAME_LENGTH) {
            GameDataManager.savedGames[saveId] = payload;
          }
        }
      } catch (e) {
        hilog.error(0x0000, 'LittleGames', 'Failed to parse general saved games');
      }
    }
    const scoreJson = GameDataManager.persistence.read(KEY_HIGH_SCORES);
    GameDataManager.applyMapById(scoreJson, (id: string, v: number): void => {
      if (!GameDataManager.validHighScore(v)) { return; }
      const g: GameInfo | undefined = GameDataManager.findCatalogGame(id);
      if (g !== undefined) { g.highScore = v; }
      else { GameDataManager.archivedHighScores[id] = v; }
    });
    const timeJson = GameDataManager.persistence.read(KEY_PLAY_TIMES);
    GameDataManager.applyMapById(timeJson, (id: string, v: number): void => {
      if (!Number.isFinite(v) || v < 0 || v > Number.MAX_SAFE_INTEGER) { return; }
      const floored: number = Math.floor(v);
      const g: GameInfo | undefined = GameDataManager.findCatalogGame(id);
      if (g !== undefined) { g.playTimeMs = floored; }
      else {
        GameDataManager.archivedPlayTimesMs[id] = floored;
        if (floored > 0) { GameDataManager.markPlayed(id); }
      }
    });
    GameDataManager.gameStarts = {};
    GameDataManager.gameStartsDirty = false;
    const startsJson = GameDataManager.persistence.read(KEY_GAME_STARTS);
    GameDataManager.applyMapById(startsJson, (id: string, v: number): void => {
      if (Number.isSafeInteger(v) && v > 0) { GameDataManager.gameStarts[id] = v; }
    });
    const playedJson = GameDataManager.persistence.read(KEY_PLAYED_GAMES);
    GameDataManager.playedGameIds = GameDataManager.restoreGameIds(playedJson);
    if (playedJson.length === 0) {
      // 旧次数只用于保留「已玩游戏」数量，无法换算为时长。
      const countJson = GameDataManager.persistence.read(KEY_PLAY_COUNTS);
      GameDataManager.applyMapById(countJson, (id: string, v: number): void => {
        if (Number.isFinite(v) && v > 0) { GameDataManager.markPlayed(id); }
      });
    }
    const recentJson = GameDataManager.persistence.read(KEY_RECENT_GAMES);
    GameDataManager.recentGameIds = GameDataManager.restoreGameIds(recentJson);
    for (let i = 0; i < GameDataManager.recentGameIds.length; i++) {
      GameDataManager.markPlayed(GameDataManager.recentGameIds[i]);
    }
    for (let i = 0; i < GameDataManager.catalog.length; i++) {
      const game: GameInfo = GameDataManager.catalog[i];
      if (game.playTimeMs > 0) { GameDataManager.markPlayed(game.id); }
    }
    // 旧版本只保存已玩标记、最近顺序或累计时长，无法推算真实游玩日期。
    GameDataManager.lastPlayedAtByGame = {};
    const lastPlayedJson = GameDataManager.persistence.read(KEY_LAST_PLAYED_AT);
    GameDataManager.applyMapById(lastPlayedJson, (id: string, v: number): void => {
      if (Number.isFinite(v) && v > 0 && v <= MAX_DATE_TIMESTAMP_MS) {
        GameDataManager.lastPlayedAtByGame[id] = Math.floor(v);
        GameDataManager.markPlayed(id);
      }
    });
    // 恢复用户设置
    const settingsJson = GameDataManager.persistence.read(KEY_SETTINGS);
    if (settingsJson.length > 0) {
      try {
        const parsed = JSON.parse(settingsJson) as Record<string, boolean | string | number>;
        const keys = Object.keys(parsed);
        for (let i = 0; i < keys.length; i++) {
          const value = parsed[keys[i]];
          if (typeof value === 'boolean' || typeof value === 'string') {
            GameDataManager.settings[keys[i]] = value;
          } else if (keys[i] === 'soundVolume' && typeof value === 'number' && Number.isFinite(value) &&
            value >= GameSound.MIN_VOLUME && value <= GameSound.MAX_VOLUME) {
            GameDataManager.settings.soundVolume = GameSound.normalizeVolume(value);
          }
        }
      } catch (e) {
        hilog.error(0x0000, 'LittleGames', 'Failed to parse settings, fallback to defaults');
      }
    }
    const favoritesJson: string = GameDataManager.persistence.read(KEY_FAVORITE_GAMES);
    if (favoritesJson.length > 0) {
      try {
        const parsedFavs: string[] = JSON.parse(favoritesJson) as string[];
        if (Array.isArray(parsedFavs)) {
          for (let i = 0; i < parsedFavs.length; i++) {
            const favId: string = parsedFavs[i];
            if (typeof favId === 'string' && isGameAvailable(favId) &&
              GameDataManager.games.some((g: GameInfo): boolean => g.id === favId) &&
              !GameDataManager.favoriteGameIds.includes(favId)) {
              GameDataManager.favoriteGameIds.push(favId);
            }
          }
        }
      } catch (e) {
        hilog.error(0x0000, 'LittleGames', 'Failed to parse favorite games');
      }
    }
    const playDatesJson: string = GameDataManager.persistence.read(KEY_PLAY_DATES);
    if (playDatesJson.length > 0) {
      try {
        const parsedDates: string[] = JSON.parse(playDatesJson) as string[];
        if (Array.isArray(parsedDates)) {
          const validDates: string[] = [];
          for (let i = 0; i < parsedDates.length; i++) {
            const entry: string = parsedDates[i];
            if (typeof entry === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(entry) && !validDates.includes(entry)) {
              validDates.push(entry);
            }
          }
          validDates.sort();
          GameDataManager.playDates = validDates.length > MAX_PLAY_DATES ?
            validDates.slice(validDates.length - MAX_PLAY_DATES) : validDates;
        }
      } catch (e) {
        hilog.error(0x0000, 'LittleGames', 'Failed to parse play dates');
      }
    }
    const dailyJson: string = GameDataManager.persistence.read(KEY_DAILY_CHALLENGES);
    if (dailyJson.length > 0) {
      try {
        const parsedDaily: Record<string, number> = JSON.parse(dailyJson) as Record<string, number>;
        if (parsedDaily !== null && typeof parsedDaily === 'object' && !Array.isArray(parsedDaily)) {
          GameDataManager.dailyChallenges = GameDataManager.sanitizeDailyMap(parsedDaily);
        }
      } catch (e) {
        hilog.error(0x0000, 'LittleGames', 'Failed to parse daily challenges');
      }
    }
  }

  private static sanitizeDailyMap(raw: Record<string, number>): Record<string, number> {
    const validKeys: string[] = [];
    const staged: Record<string, number> = {};
    const keys: string[] = Object.keys(raw);
    for (let i: number = 0; i < keys.length; i++) {
      const key: string = keys[i];
      const value: number | undefined = raw[key];
      if (isValidDailyDateKey(key) && typeof value === 'number' && Number.isSafeInteger(value) &&
        value >= 0 && value <= 1000000000) {
        validKeys.push(key);
        staged[key] = value;
      }
    }
    validKeys.sort();
    const trimmed: string[] = validKeys.length > MAX_DAILY_CHALLENGES
      ? validKeys.slice(validKeys.length - MAX_DAILY_CHALLENGES)
      : validKeys;
    const result: Record<string, number> = {};
    for (let i: number = 0; i < trimmed.length; i++) {
      result[trimmed[i]] = staged[trimmed[i]];
    }
    return result;
  }

  private static restoreGameIds(json: string): string[] {
    const result: string[] = [];
    if (json.length === 0) { return result; }
    try {
      const ids: string[] = JSON.parse(json) as string[];
      if (!Array.isArray(ids)) { return result; }
      for (let i = 0; i < ids.length; i++) {
        const id: string = ids[i];
        if (typeof id === 'string' && GameDataManager.isKnownGameId(id) && !result.includes(id)) {
          result.push(id);
        }
      }
    } catch (e) {
      hilog.error(0x0000, 'LittleGames', 'Failed to parse played game IDs');
    }
    return result;
  }

  private static markPlayed(id: string): void {
    if (!GameDataManager.playedGameIds.includes(id)) { GameDataManager.playedGameIds.push(id); }
  }

  private static applyMapById(json: string, apply: (id: string, v: number) => void): void {
    if (json.length === 0) { return; }
    try {
      const map = JSON.parse(json) as Record<string, number>;
      const keys = Object.keys(map);
      for (let i = 0; i < keys.length; i++) {
        const key: string = keys[i];
        const value: number | undefined = map[key];
        if (GameDataManager.isKnownGameId(key) && typeof value === 'number') { apply(key, value); }
      }
    } catch (e) {
      // 数据损坏时回退到默认值，但要留痕便于排查
      hilog.error(0x0000, 'LittleGames', 'Failed to parse persisted game data, fallback to defaults');
    }
  }

  private static writeSnapshot(): void {
    const scores: Record<string, number> = {};
    const times: Record<string, number> = {};
    // 撤下只影响展示与启动；设置或其他战绩落盘不能删除这些玩法的旧记录。
    for (let i = 0; i < GameDataManager.catalog.length; i++) {
      const game: GameInfo = GameDataManager.catalog[i];
      scores[game.id] = game.highScore;
      times[game.id] = game.playTimeMs;
    }
    const archivedScoreKeys: string[] = Object.keys(GameDataManager.archivedHighScores);
    for (let i = 0; i < archivedScoreKeys.length; i++) {
      const key: string = archivedScoreKeys[i];
      scores[key] = GameDataManager.archivedHighScores[key];
    }
    const archivedTimeKeys: string[] = Object.keys(GameDataManager.archivedPlayTimesMs);
    for (let i = 0; i < archivedTimeKeys.length; i++) {
      const key: string = archivedTimeKeys[i];
      times[key] = GameDataManager.archivedPlayTimesMs[key];
    }
    GameDataManager.persistence.write(KEY_HIGH_SCORES, JSON.stringify(scores));
    if (GameDataManager.modeRecordsDirty || Object.keys(GameDataManager.modeRecords).length > 0) {
      if (GameDataManager.persistence.write(KEY_MODE_RECORDS, JSON.stringify(GameDataManager.modeRecords))) {
        GameDataManager.modeRecordsDirty = false;
      }
    }
    GameDataManager.persistence.write(KEY_PLAY_TIMES, JSON.stringify(times));
    if (GameDataManager.gameStartsDirty) {
      if (GameDataManager.persistence.write(KEY_GAME_STARTS, JSON.stringify(GameDataManager.gameStarts))) {
        GameDataManager.gameStartsDirty = false;
      }
    }
    GameDataManager.persistence.write(KEY_PLAYED_GAMES, JSON.stringify(GameDataManager.playedGameIds));
    GameDataManager.persistence.write(KEY_SETTINGS, JSON.stringify(GameDataManager.settings));
    GameDataManager.persistence.write(KEY_RECENT_GAMES, JSON.stringify(GameDataManager.recentGameIds));
    GameDataManager.persistence.write(KEY_LAST_PLAYED_AT, JSON.stringify(GameDataManager.lastPlayedAtByGame));
    if (GameDataManager.savedGamesDirty) {
      const ok2048: boolean = GameDataManager.persistence.write(KEY_SAVED_2048, GameDataManager.saved2048);
      const okSudoku: boolean = GameDataManager.persistence.write(KEY_SAVED_SUDOKU, GameDataManager.savedSudoku);
      let okGeneral: boolean = true;
      if (Object.keys(GameDataManager.savedGames).length > 0 || GameDataManager.persistence.read(KEY_SAVED_GAMES).length > 0) {
        okGeneral = GameDataManager.persistence.write(KEY_SAVED_GAMES, JSON.stringify(GameDataManager.savedGames));
      }
      if (ok2048 && okSudoku && okGeneral) {
        GameDataManager.savedGamesDirty = false;
      }
    }
    if (GameDataManager.favoritesDirty) {
      if (GameDataManager.persistence.write(KEY_FAVORITE_GAMES, JSON.stringify(GameDataManager.favoriteGameIds))) {
        GameDataManager.favoritesDirty = false;
      }
    }
    if (GameDataManager.playDatesDirty) {
      if (GameDataManager.persistence.write(KEY_PLAY_DATES, JSON.stringify(GameDataManager.playDates))) {
        GameDataManager.playDatesDirty = false;
      }
    }
    if (GameDataManager.dailyChallengesDirty) {
      if (GameDataManager.persistence.write(KEY_DAILY_CHALLENGES, JSON.stringify(GameDataManager.dailyChallenges))) {
        GameDataManager.dailyChallengesDirty = false;
      }
    }
  }

  static flushNow(): void { GameDataManager.persistence.flushNow(); }

  static getAllGames(): GameInfo[] {
    return GameDataManager.games.map((game: GameInfo) => GameDataManager.summaryGame(game));
  }
  /** Fold display statistics only; original per-game records stay unchanged on disk. */
  private static summaryGame(game: GameInfo): GameInfo {
    const modes: string[] = modesForGame(game.id);
    if (modes.length === 1) { return game; }
    let time: number = 0; let score: number = 0;
    GameDataManager.catalog.forEach((entry: GameInfo) => {
      if (modes.includes(entry.id)) { time += entry.playTimeMs; score = Math.max(score, entry.highScore); }
    });
    return { id: game.id, name: game.name, category: game.category, icon: game.icon,
      description: game.description, scoreLabel: game.scoreLabel, highScore: score, playTimeMs: time };
  }
  private static lastPlayed(id: string): number {
    let result: number = 0;
    modesForGame(id).forEach((mode: string) => { result = Math.max(result, GameDataManager.lastPlayedAtByGame[mode] ?? 0); });
    return result;
  }

  /** Persist versioned, bounded game snapshots for all available games. */
  static getSavedGame(gameId: string): string {
    if (gameId === '2048') { return GameDataManager.saved2048; }
    if (gameId === 'sudoku') { return GameDataManager.savedSudoku; }
    if (!isGameAvailable(gameId)) { return ''; }
    const saved: string | undefined = GameDataManager.savedGames[gameId];
    return typeof saved === 'string' ? saved : '';
  }

  static setSavedGame(gameId: string, payload: string): void {
    if (gameId === '2048' || gameId === 'sudoku') {
      if (payload.length > MAX_SAVED_GAME_LENGTH) {
        hilog.error(0x0000, 'LittleGames', 'Rejected unsupported or oversized local game snapshot');
        return;
      }
      if (GameDataManager.getSavedGame(gameId) === payload) { return; }
      if (gameId === '2048') { GameDataManager.saved2048 = payload; }
      else { GameDataManager.savedSudoku = payload; }
      GameDataManager.savedGamesDirty = true;
      GameDataManager.persistence.schedule();
      return;
    }
    if (payload.length > MAX_GENERAL_SAVED_GAME_LENGTH || !isGameAvailable(gameId) ||
      !GameDataManager.games.some((g: GameInfo): boolean => g.id === gameId)) {
      hilog.error(0x0000, 'LittleGames', 'Rejected unsupported or oversized local game snapshot');
      return;
    }
    const existing: string = GameDataManager.getSavedGame(gameId);
    if (existing === payload) { return; }
    if (payload.length === 0) {
      const next: Record<string, string> = {};
      const keys: string[] = Object.keys(GameDataManager.savedGames);
      for (let i: number = 0; i < keys.length; i++) {
        if (keys[i] !== gameId) { next[keys[i]] = GameDataManager.savedGames[keys[i]]; }
      }
      GameDataManager.savedGames = next;
    } else {
      GameDataManager.savedGames[gameId] = payload;
    }
    GameDataManager.savedGamesDirty = true;
    GameDataManager.persistence.schedule();
  }

  static getSavedGameIds(): string[] {
    const ids: string[] = [];
    if (GameDataManager.saved2048.length > 0) { ids.push('2048'); }
    if (GameDataManager.savedSudoku.length > 0) { ids.push('sudoku'); }
    const keys: string[] = Object.keys(GameDataManager.savedGames);
    for (let i: number = 0; i < keys.length; i++) {
      const id: string = keys[i];
      if (id !== '2048' && id !== 'sudoku' && isGameAvailable(id) && GameDataManager.savedGames[id].length > 0) {
        ids.push(id);
      }
    }
    return ids.sort((a: string, b: string): number => GameDataManager.lastPlayed(b) - GameDataManager.lastPlayed(a));
  }

  /** Clearing data invalidates snapshots held by an already-open game page. */
  static getSavedGameRevision(): number { return GameDataManager.savedGameRevision; }

  static getGamesByCategory(category: GameCategory): GameInfo[] {
    return GameDataManager.getAllGames().filter(g => g.category === category);
  }

  static getGameById(id: string): GameInfo | undefined {
    const game: GameInfo | undefined = GameDataManager.games.find(g => g.id === id);
    return game === undefined ? undefined : GameDataManager.summaryGame(game);
  }

  static updateHighScore(id: string, score: number): void {
    if (!GameDataManager.validHighScore(score)) { return; }
    const game = GameDataManager.games.find(g => g.id === id);
    if (game && score > game.highScore) {
      game.highScore = score;
      GameDataManager.persistence.schedule();
    }
  }

  private static validHighScore(score: number): boolean {
    return Number.isFinite(score) && score >= 0 && score <= Number.MAX_SAFE_INTEGER;
  }

  static recordGameStarted(id: string): void {
    if (GameDataManager.getGameById(id) === undefined) { return; }
    const count: number = GameDataManager.gameStarts[id] ?? 0;
    if (count < Number.MAX_SAFE_INTEGER) {
      GameDataManager.gameStarts[id] = count + 1;
      GameDataManager.gameStartsDirty = true;
    }
    GameDataManager.recordPlayDate();
    GameDataManager.recordGamePlayed(id);
  }

  private static formatLocalDate(nowMs: number): string {
    const d: Date = new Date(nowMs);
    const y: string = d.getFullYear().toString();
    const m: string = (d.getMonth() + 1).toString().padStart(2, '0');
    const day: string = d.getDate().toString().padStart(2, '0');
    return y + '-' + m + '-' + day;
  }

  static recordPlayDate(nowMs: number = Date.now()): void {
    const key: string = GameDataManager.formatLocalDate(nowMs);
    if (!GameDataManager.playDates.includes(key)) {
      GameDataManager.playDates.push(key);
      GameDataManager.playDates.sort();
      if (GameDataManager.playDates.length > MAX_PLAY_DATES) {
        GameDataManager.playDates = GameDataManager.playDates.slice(GameDataManager.playDates.length - MAX_PLAY_DATES);
      }
      GameDataManager.playDatesDirty = true;
      GameDataManager.persistence.schedule();
    }
  }

  static getCurrentStreak(nowMs: number = Date.now()): number {
    if (GameDataManager.playDates.length === 0) { return 0; }
    const dateSet: Set<string> = new Set<string>(GameDataManager.playDates);
    const d: Date = new Date(nowMs);
    let cursor: Date = new Date(d.getFullYear(), d.getMonth(), d.getDate());
    if (!dateSet.has(GameDataManager.formatLocalDate(cursor.getTime()))) {
      cursor = new Date(cursor.getFullYear(), cursor.getMonth(), cursor.getDate() - 1);
      if (!dateSet.has(GameDataManager.formatLocalDate(cursor.getTime()))) {
        return 0;
      }
    }
    let streak: number = 0;
    while (dateSet.has(GameDataManager.formatLocalDate(cursor.getTime()))) {
      streak++;
      cursor = new Date(cursor.getFullYear(), cursor.getMonth(), cursor.getDate() - 1);
    }
    return streak;
  }

  static getTotalPlayDays(): number {
    return GameDataManager.playDates.length;
  }

  static recordDailyChallengeCompleted(dateKey: string, score: number): boolean {
    if (!isValidDailyDateKey(dateKey) || !Number.isFinite(score) || score < 0) { return false; }
    const safeScore: number = Math.min(1000000000, Math.floor(score));
    const existing: number = GameDataManager.dailyChallenges[dateKey] ?? -1;
    if (existing < 0 || safeScore > existing) {
      GameDataManager.dailyChallenges[dateKey] = safeScore;
      GameDataManager.dailyChallenges = GameDataManager.sanitizeDailyMap(GameDataManager.dailyChallenges);
      GameDataManager.dailyChallengesDirty = true;
    }
    GameDataManager.recordPlayDate();
    GameDataManager.persistence.schedule();
    return true;
  }

  static isDailyChallengeCompleted(dateKey: string): boolean {
    return GameDataManager.dailyChallenges[dateKey] !== undefined;
  }

  static getDailyChallengeDates(): string[] {
    return Object.keys(GameDataManager.dailyChallenges).sort();
  }

  static getDailyChallengeRecords(): Record<string, number> {
    const copy: Record<string, number> = {};
    const keys: string[] = Object.keys(GameDataManager.dailyChallenges);
    for (let i: number = 0; i < keys.length; i++) {
      copy[keys[i]] = GameDataManager.dailyChallenges[keys[i]];
    }
    return copy;
  }

  static getDailyChallengeStreak(nowMs: number = Date.now()): number {
    return dailyChallengeStreak(GameDataManager.getDailyChallengeDates(), GameDataManager.formatLocalDate(nowMs));
  }

  static exportBackupJson(includeSaves: boolean = true): string {
    const highScores: Record<string, number> = {};
    const playTimesMs: Record<string, number> = {};
    for (let i: number = 0; i < GameDataManager.catalog.length; i++) {
      const game: GameInfo = GameDataManager.catalog[i];
      if (game.highScore > 0) { highScores[game.id] = game.highScore; }
      if (game.playTimeMs > 0) { playTimesMs[game.id] = game.playTimeMs; }
    }
    const archivedScoreKeys: string[] = Object.keys(GameDataManager.archivedHighScores);
    for (let i: number = 0; i < archivedScoreKeys.length; i++) {
      const key: string = archivedScoreKeys[i];
      if (GameDataManager.archivedHighScores[key] > 0) { highScores[key] = GameDataManager.archivedHighScores[key]; }
    }
    const archivedTimeKeys: string[] = Object.keys(GameDataManager.archivedPlayTimesMs);
    for (let i: number = 0; i < archivedTimeKeys.length; i++) {
      const key: string = archivedTimeKeys[i];
      if (GameDataManager.archivedPlayTimesMs[key] > 0) { playTimesMs[key] = GameDataManager.archivedPlayTimesMs[key]; }
    }
    const gameStarts: Record<string, number> = {};
    const startKeys: string[] = Object.keys(GameDataManager.gameStarts);
    for (let i: number = 0; i < startKeys.length; i++) {
      const key: string = startKeys[i];
      if (GameDataManager.gameStarts[key] > 0) { gameStarts[key] = GameDataManager.gameStarts[key]; }
    }
    const modeRecords: Record<string, number> = {};
    const modeKeys: string[] = Object.keys(GameDataManager.modeRecords);
    for (let i: number = 0; i < modeKeys.length; i++) {
      modeRecords[modeKeys[i]] = GameDataManager.modeRecords[modeKeys[i]];
    }
    const lastPlayedAt: Record<string, number> = {};
    const lastKeys: string[] = Object.keys(GameDataManager.lastPlayedAtByGame);
    for (let i: number = 0; i < lastKeys.length; i++) {
      lastPlayedAt[lastKeys[i]] = GameDataManager.lastPlayedAtByGame[lastKeys[i]];
    }
    const settingsCopy: Record<string, boolean | string | number> = {};
    const settingsKeys: string[] = Object.keys(GameDataManager.settings);
    for (let i: number = 0; i < settingsKeys.length; i++) {
      settingsCopy[settingsKeys[i]] = GameDataManager.settings[settingsKeys[i]];
    }
    const payload: BackupPayload = {
      version: 1,
      app: 'LittleGames',
      exportedAt: Date.now(),
      highScores: highScores,
      playTimesMs: playTimesMs,
      gameStarts: gameStarts,
      modeRecords: modeRecords,
      playedGames: GameDataManager.playedGameIds.slice(),
      recentGames: GameDataManager.recentGameIds.slice(),
      lastPlayedAt: lastPlayedAt,
      favorites: GameDataManager.favoriteGameIds.slice(),
      playDates: GameDataManager.playDates.slice(),
      dailyChallenges: GameDataManager.getDailyChallengeRecords(),
      settings: settingsCopy
    };
    if (includeSaves) {
      const saves: Record<string, string> = {};
      if (GameDataManager.saved2048.length > 0) { saves['2048'] = GameDataManager.saved2048; }
      if (GameDataManager.savedSudoku.length > 0) { saves['sudoku'] = GameDataManager.savedSudoku; }
      const saveKeys: string[] = Object.keys(GameDataManager.savedGames);
      for (let i: number = 0; i < saveKeys.length; i++) {
        const key: string = saveKeys[i];
        if (GameDataManager.savedGames[key].length > 0) { saves[key] = GameDataManager.savedGames[key]; }
      }
      payload.savedGames = saves;
    }
    return JSON.stringify(payload);
  }

  static importBackupJson(raw: string): BackupImportResult {
    if (typeof raw !== 'string' || raw.length === 0 || raw.length > MAX_BACKUP_JSON_LENGTH ||
      utf8ByteLength(raw) > MAX_BACKUP_JSON_LENGTH) {
      return new BackupImportResult(false, 'too_large', 0, 0, 0);
    }
    let parsed: BackupPayload;
    try {
      parsed = JSON.parse(raw) as BackupPayload;
    } catch (e) {
      return new BackupImportResult(false, 'invalid_json', 0, 0, 0);
    }
    if (!isPlainRecord(parsed) || parsed.version !== 1 || parsed.app !== 'LittleGames') {
      return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
    }
    if (typeof parsed.exportedAt !== 'number' || !Number.isSafeInteger(parsed.exportedAt) ||
      parsed.exportedAt < 0 || parsed.exportedAt > MAX_DATE_TIMESTAMP_MS) {
      return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
    }
    if (!isPlainRecord(parsed.highScores) || !isPlainRecord(parsed.playTimesMs) ||
      !isPlainRecord(parsed.gameStarts) || !isPlainRecord(parsed.modeRecords) ||
      !Array.isArray(parsed.playedGames) || !Array.isArray(parsed.recentGames) ||
      !isPlainRecord(parsed.lastPlayedAt) || !Array.isArray(parsed.favorites) ||
      !Array.isArray(parsed.playDates) || !isPlainRecord(parsed.dailyChallenges) ||
      !isPlainRecord(parsed.settings)) {
      return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
    }

    const highScoresMap: Record<string, number> = parsed.highScores as Record<string, number>;
    const playTimesMap: Record<string, number> = parsed.playTimesMs as Record<string, number>;
    const gameStartsMap: Record<string, number> = parsed.gameStarts as Record<string, number>;
    const modeRecordsMap: Record<string, number> = parsed.modeRecords as Record<string, number>;
    const playedGamesArr: string[] = parsed.playedGames as string[];
    const recentGamesArr: string[] = parsed.recentGames as string[];
    const lastPlayedMap: Record<string, number> = parsed.lastPlayedAt as Record<string, number>;
    const favoritesArr: string[] = parsed.favorites as string[];
    const playDatesArr: string[] = parsed.playDates as string[];
    const dailyMap: Record<string, number> = parsed.dailyChallenges as Record<string, number>;
    const settingsMap: Record<string, boolean | string | number> = parsed.settings as Record<string, boolean | string | number>;

    const stagedScores: Record<string, number> = {};
    const stagedArchivedScores: Record<string, number> = {};
    const stagedTimes: Record<string, number> = {};
    const stagedArchivedTimes: Record<string, number> = {};
    const stagedStarts: Record<string, number> = {};
    const stagedModes: Record<string, number> = {};
    const stagedPlayed: string[] = [];
    const stagedRecent: string[] = [];
    const stagedLastPlayed: Record<string, number> = {};
    const stagedFavorites: string[] = [];
    const stagedPlayDates: string[] = [];
    const stagedDailyRaw: Record<string, number> = {};
    const stagedSettings: Record<string, boolean | string | number> = {};
    let stagedSaved2048: string = '';
    let stagedSavedSudoku: string = '';
    const stagedSavedGames: Record<string, string> = {};
    const touchedGames: Set<string> = new Set<string>();

    const scoreKeys: string[] = Object.keys(highScoresMap);
    for (let i: number = 0; i < scoreKeys.length; i++) {
      const id: string = scoreKeys[i];
      const v: number | undefined = highScoresMap[id];
      if (!GameDataManager.isKnownGameId(id) || typeof v !== 'number' || !Number.isSafeInteger(v) || v < 0) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      if (GameDataManager.findCatalogGame(id) !== undefined) { stagedScores[id] = v; }
      else { stagedArchivedScores[id] = v; }
      if (v > 0) { touchedGames.add(id); }
    }

    const timeKeys: string[] = Object.keys(playTimesMap);
    for (let i: number = 0; i < timeKeys.length; i++) {
      const id: string = timeKeys[i];
      const v: number | undefined = playTimesMap[id];
      if (!GameDataManager.isKnownGameId(id) || typeof v !== 'number' || !Number.isSafeInteger(v) || v < 0) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      if (GameDataManager.findCatalogGame(id) !== undefined) { stagedTimes[id] = v; }
      else { stagedArchivedTimes[id] = v; }
      if (v > 0) { touchedGames.add(id); }
    }

    const startKeys: string[] = Object.keys(gameStartsMap);
    for (let i: number = 0; i < startKeys.length; i++) {
      const id: string = startKeys[i];
      const v: number | undefined = gameStartsMap[id];
      if (!GameDataManager.isKnownGameId(id) || typeof v !== 'number' || !Number.isSafeInteger(v) || v < 0) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      if (v >= 1) { stagedStarts[id] = v; }
    }

    const modeKeys: string[] = Object.keys(modeRecordsMap);
    for (let i: number = 0; i < modeKeys.length; i++) {
      const key: string = modeKeys[i];
      const v: number | undefined = modeRecordsMap[key];
      if (key.length === 0 || key.length > 80 || typeof v !== 'number' || !Number.isSafeInteger(v) ||
        v < 0 || v > 1000000000) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      stagedModes[key] = v;
    }

    for (let i: number = 0; i < playedGamesArr.length; i++) {
      const id: string = playedGamesArr[i];
      if (typeof id !== 'string' || !GameDataManager.isKnownGameId(id)) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      if (!stagedPlayed.includes(id)) { stagedPlayed.push(id); }
    }

    for (let i: number = 0; i < recentGamesArr.length; i++) {
      const id: string = recentGamesArr[i];
      if (typeof id !== 'string' || !GameDataManager.isKnownGameId(id)) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      if (!stagedRecent.includes(id)) { stagedRecent.push(id); }
      if (!stagedPlayed.includes(id)) { stagedPlayed.push(id); }
    }

    const lastPlayedKeys: string[] = Object.keys(lastPlayedMap);
    for (let i: number = 0; i < lastPlayedKeys.length; i++) {
      const id: string = lastPlayedKeys[i];
      const v: number | undefined = lastPlayedMap[id];
      if (!GameDataManager.isKnownGameId(id) || typeof v !== 'number' || !Number.isSafeInteger(v) ||
        v < 1 || v > MAX_DATE_TIMESTAMP_MS) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      stagedLastPlayed[id] = v;
      if (!stagedPlayed.includes(id)) { stagedPlayed.push(id); }
    }

    // Mirror restore() normalization so immediate in-memory state matches post-reboot state.
    for (let i: number = 0; i < timeKeys.length; i++) {
      const id: string = timeKeys[i];
      if ((playTimesMap[id] ?? 0) > 0 && !stagedPlayed.includes(id)) {
        stagedPlayed.push(id);
      }
    }

    for (let i: number = 0; i < favoritesArr.length; i++) {
      const id: string = favoritesArr[i];
      if (typeof id !== 'string' || !isGameAvailable(id) ||
        !GameDataManager.games.some((g: GameInfo): boolean => g.id === id)) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      if (!stagedFavorites.includes(id)) { stagedFavorites.push(id); }
    }

    for (let i: number = 0; i < playDatesArr.length; i++) {
      const key: string = playDatesArr[i];
      if (typeof key !== 'string' || !isValidPlayDateKey(key)) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      if (!stagedPlayDates.includes(key)) { stagedPlayDates.push(key); }
    }
    stagedPlayDates.sort();
    const finalPlayDates: string[] = stagedPlayDates.length > MAX_PLAY_DATES
      ? stagedPlayDates.slice(stagedPlayDates.length - MAX_PLAY_DATES)
      : stagedPlayDates;

    const dailyKeys: string[] = Object.keys(dailyMap);
    for (let i: number = 0; i < dailyKeys.length; i++) {
      const key: string = dailyKeys[i];
      const v: number | undefined = dailyMap[key];
      if (!isValidDailyDateKey(key) || typeof v !== 'number' || !Number.isSafeInteger(v) ||
        v < 0 || v > 1000000000) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      stagedDailyRaw[key] = v;
    }
    const stagedDaily: Record<string, number> = GameDataManager.sanitizeDailyMap(stagedDailyRaw);

    const hapticsVal: boolean | string | number | undefined = settingsMap.hapticsEnabled;
    const soundVal: boolean | string | number | undefined = settingsMap.soundEnabled;
    const volumeVal: boolean | string | number | undefined = settingsMap.soundVolume;
    const themeVal: boolean | string | number | undefined = settingsMap.themeMode;
    const diffVal: boolean | string | number | undefined = settingsMap.defaultDifficulty;
    const rememberVal: boolean | string | number | undefined = settingsMap.rememberDifficulty;
    const confirmExitVal: boolean | string | number | undefined = settingsMap.confirmExitEnabled;
    if (typeof hapticsVal !== 'boolean' || typeof soundVal !== 'boolean' ||
      typeof volumeVal !== 'number' || !Number.isInteger(volumeVal) ||
      volumeVal < GameSound.MIN_VOLUME || volumeVal > GameSound.MAX_VOLUME ||
      (themeVal !== 'system' && themeVal !== 'light' && themeVal !== 'dark') ||
      (diffVal !== GameDifficulty.EASY && diffVal !== GameDifficulty.NORMAL && diffVal !== GameDifficulty.HARD) ||
      typeof rememberVal !== 'boolean' || typeof confirmExitVal !== 'boolean') {
      return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
    }
    const settingsKeys: string[] = Object.keys(settingsMap);
    for (let i: number = 0; i < settingsKeys.length; i++) {
      const key: string = settingsKeys[i];
      const value: boolean | string | number | undefined = settingsMap[key];
      if (key === 'hapticsEnabled' || key === 'soundEnabled' || key === 'soundVolume' ||
        key === 'themeMode' || key === 'defaultDifficulty' || key === 'rememberDifficulty' ||
        key === 'confirmExitEnabled') {
        if (value !== undefined) { stagedSettings[key] = value; }
      } else if (key.startsWith('difficulty_')) {
        const gameId: string = key.substring('difficulty_'.length);
        if (!GameDataManager.isKnownGameId(gameId) ||
          (value !== GameDifficulty.EASY && value !== GameDifficulty.NORMAL && value !== GameDifficulty.HARD)) {
          return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
        }
        stagedSettings[key] = value;
      } else if (key.startsWith('mode_')) {
        const gameId: string = key.substring('mode_'.length);
        if (!GameDataManager.isKnownGameId(gameId) || typeof value !== 'string' ||
          !modesForGame(gameId).includes(value)) {
          return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
        }
        stagedSettings[key] = value;
      } else if (key.startsWith('chessSide_')) {
        const gameId: string = key.substring('chessSide_'.length);
        if (!BACKUP_CHESS_IDS.includes(gameId) || (value !== 'first' && value !== 'second')) {
          return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
        }
        stagedSettings[key] = value;
      } else if (key === 'sokobanMode') {
        if (value !== 'campaign' && value !== 'random') {
          return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
        }
        stagedSettings[key] = value;
      } else if (key === 'dailyFeaturedBatch') {
        if (typeof value !== 'string' || !isValidDailyFeaturedBatch(value)) {
          return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
        }
        stagedSettings[key] = value;
      } else {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
    }

    let importedSaves: number = 0;
    if (parsed.savedGames !== undefined) {
      if (!isPlainRecord(parsed.savedGames)) {
        return new BackupImportResult(false, 'invalid_schema', 0, 0, 0);
      }
      const savedMap: Record<string, string> = parsed.savedGames as Record<string, string>;
      const saveKeys: string[] = Object.keys(savedMap);
      for (let i: number = 0; i < saveKeys.length; i++) {
        const id: string = saveKeys[i];
        const payloadStr: string | undefined = savedMap[id];
        if (typeof payloadStr !== 'string' || payloadStr.length === 0 ||
          !GameSnapshotValidator.isValidSavedGame(id, payloadStr)) {
          return new BackupImportResult(false, 'invalid_snapshot', 0, 0, 0);
        }
        if (id === '2048') {
          stagedSaved2048 = payloadStr;
          importedSaves++;
        } else if (id === 'sudoku') {
          stagedSavedSudoku = payloadStr;
          importedSaves++;
        } else {
          stagedSavedGames[id] = payloadStr;
          importedSaves++;
        }
      }
    }

    if (!GameDataManager.persistence.isReady()) {
      return new BackupImportResult(false, 'storage_unavailable', 0, 0, 0);
    }

    // Build full serialized snapshot before mutating any in-memory state.
    const serializedScores: Record<string, number> = {};
    const serializedTimes: Record<string, number> = {};
    for (let i: number = 0; i < GameDataManager.catalog.length; i++) {
      const game: GameInfo = GameDataManager.catalog[i];
      serializedScores[game.id] = stagedScores[game.id] ?? 0;
      serializedTimes[game.id] = stagedTimes[game.id] ?? 0;
    }
    const archivedScoreKeys: string[] = Object.keys(stagedArchivedScores);
    for (let i: number = 0; i < archivedScoreKeys.length; i++) {
      serializedScores[archivedScoreKeys[i]] = stagedArchivedScores[archivedScoreKeys[i]];
    }
    const archivedTimeKeys: string[] = Object.keys(stagedArchivedTimes);
    for (let i: number = 0; i < archivedTimeKeys.length; i++) {
      serializedTimes[archivedTimeKeys[i]] = stagedArchivedTimes[archivedTimeKeys[i]];
    }

    const entries: PrefEntry[] = [
      new PrefEntry(KEY_HIGH_SCORES, JSON.stringify(serializedScores)),
      new PrefEntry(KEY_MODE_RECORDS, JSON.stringify(stagedModes)),
      new PrefEntry(KEY_PLAY_TIMES, JSON.stringify(serializedTimes)),
      new PrefEntry(KEY_GAME_STARTS, JSON.stringify(stagedStarts)),
      new PrefEntry(KEY_PLAYED_GAMES, JSON.stringify(stagedPlayed)),
      new PrefEntry(KEY_SETTINGS, JSON.stringify(stagedSettings)),
      new PrefEntry(KEY_RECENT_GAMES, JSON.stringify(stagedRecent)),
      new PrefEntry(KEY_LAST_PLAYED_AT, JSON.stringify(stagedLastPlayed)),
      new PrefEntry(KEY_SAVED_2048, stagedSaved2048),
      new PrefEntry(KEY_SAVED_SUDOKU, stagedSavedSudoku),
      new PrefEntry(KEY_SAVED_GAMES, JSON.stringify(stagedSavedGames)),
      new PrefEntry(KEY_FAVORITE_GAMES, JSON.stringify(stagedFavorites)),
      new PrefEntry(KEY_PLAY_DATES, JSON.stringify(finalPlayDates)),
      new PrefEntry(KEY_DAILY_CHALLENGES, JSON.stringify(stagedDaily))
    ];

    if (!GameDataManager.persistence.commitBatch(entries)) {
      return new BackupImportResult(false, 'storage_error', 0, 0, 0);
    }

    // Commit in-memory state only after persistence succeeded completely.
    for (let i: number = 0; i < GameDataManager.catalog.length; i++) {
      const g: GameInfo = GameDataManager.catalog[i];
      g.highScore = stagedScores[g.id] ?? 0;
      g.playTimeMs = stagedTimes[g.id] ?? 0;
    }
    GameDataManager.archivedHighScores = stagedArchivedScores;
    GameDataManager.archivedPlayTimesMs = stagedArchivedTimes;
    GameDataManager.gameStarts = stagedStarts;
    GameDataManager.gameStartsDirty = false;
    GameDataManager.modeRecords = stagedModes;
    GameDataManager.modeRecordsDirty = false;
    GameDataManager.playedGameIds = stagedPlayed;
    GameDataManager.recentGameIds = stagedRecent;
    GameDataManager.lastPlayedAtByGame = stagedLastPlayed;
    GameDataManager.favoriteGameIds = stagedFavorites;
    GameDataManager.favoritesDirty = false;
    GameDataManager.playDates = finalPlayDates;
    GameDataManager.playDatesDirty = false;
    GameDataManager.dailyChallenges = stagedDaily;
    GameDataManager.dailyChallengesDirty = false;
    GameDataManager.settings = stagedSettings;
    GameDataManager.saved2048 = stagedSaved2048;
    GameDataManager.savedSudoku = stagedSavedSudoku;
    GameDataManager.savedGames = stagedSavedGames;
    GameDataManager.savedGamesDirty = false;
    GameDataManager.savedGameRevision++;
    gameSound.setEnabled(GameDataManager.getSetting('soundEnabled', true));
    gameSound.setVolume(GameDataManager.getSoundVolume());
    return new BackupImportResult(true, '', touchedGames.size, Object.keys(stagedDaily).length, importedSaves);
  }

  static isFavorite(id: string): boolean {
    return GameDataManager.favoriteGameIds.includes(id);
  }

  static getFavoriteGameIds(): string[] {
    return GameDataManager.favoriteGameIds.filter((id: string): boolean => isGameAvailable(id));
  }

  static getFavoriteGames(): GameInfo[] {
    const result: GameInfo[] = [];
    for (let i = 0; i < GameDataManager.favoriteGameIds.length; i++) {
      const game: GameInfo | undefined = GameDataManager.getGameById(GameDataManager.favoriteGameIds[i]);
      if (game !== undefined) { result.push(game); }
    }
    return result;
  }

  static toggleFavorite(id: string): boolean {
    if (!isGameAvailable(id) || !GameDataManager.games.some((g: GameInfo): boolean => g.id === id)) {
      return false;
    }
    const existingIdx: number = GameDataManager.favoriteGameIds.indexOf(id);
    if (existingIdx >= 0) {
      GameDataManager.favoriteGameIds = GameDataManager.favoriteGameIds.filter((item: string): boolean => item !== id);
      GameDataManager.favoritesDirty = true;
      GameDataManager.persistence.schedule();
      return false;
    }
    GameDataManager.favoriteGameIds = [id].concat(GameDataManager.favoriteGameIds);
    GameDataManager.favoritesDirty = true;
    GameDataManager.persistence.schedule();
    return true;
  }

  static getPlayCount(id: string): number {
    let count: number = 0;
    modesForGame(id).forEach((mode: string) => { count += GameDataManager.gameStarts[mode] ?? 0; });
    return count;
  }

  static getTotalStarts(): number {
    let total: number = 0;
    for (let i = 0; i < GameDataManager.games.length; i++) {
      total += GameDataManager.getPlayCount(GameDataManager.games[i].id);
    }
    return total;
  }

  static getFrequentlyPlayed(limit: number = 5): GameInfo[] {
    return GameDataManager.games.filter((game: GameInfo): boolean => GameDataManager.getPlayCount(game.id) > 0)
      .sort((a: GameInfo, b: GameInfo): number => {
        const difference: number = GameDataManager.getPlayCount(b.id) - GameDataManager.getPlayCount(a.id);
        return difference !== 0 ? difference : GameDataManager.lastPlayed(b.id) - GameDataManager.lastPlayed(a.id);
      }).slice(0, limit).map((game: GameInfo) => GameDataManager.summaryGame(game));
  }

  static recordGamePlayed(id: string): void {
    const game = GameDataManager.games.find(g => g.id === id);
    if (game) {
      GameDataManager.markPlayed(id);
      GameDataManager.lastPlayedAtByGame[id] = Date.now();
      GameDataManager.recentGameIds = [id].concat(GameDataManager.recentGameIds.filter((recentId: string) => recentId !== id));
      GameDataManager.persistence.schedule();
    }
  }

  static addPlayTime(id: string, milliseconds: number): void {
    const game: GameInfo | undefined = GameDataManager.games.find((item: GameInfo) => item.id === id);
    if (game === undefined || !Number.isFinite(milliseconds) || milliseconds < 1) { return; }
    const elapsed: number = Math.floor(milliseconds);
    if (elapsed > Number.MAX_SAFE_INTEGER - game.playTimeMs) { return; }
    game.playTimeMs += elapsed;
    GameDataManager.markPlayed(id);
    GameDataManager.persistence.schedule();
  }

  static getTotalPlayTimeMs(): number {
    let total: number = 0;
    GameDataManager.getAllGames().forEach((game: GameInfo) => { total += game.playTimeMs; });
    return total;
  }

  static getTopGames(limit: number = 5): GameInfo[] {
    return GameDataManager.getAllGames().sort((a, b) => b.highScore - a.highScore).slice(0, limit);
  }

  /** 按累计游玩时长排序，与最高分排行、最近顺序区分。 */
  static getMostPlayed(limit: number = 5): GameInfo[] {
    return GameDataManager.getAllGames().sort((a, b) => b.playTimeMs - a.playTimeMs).slice(0, limit);
  }

  /** 最近进入顺序，与累计时长无关。 */
  static getRecentlyPlayed(limit: number = 5): GameInfo[] {
    const result: GameInfo[] = [];
    for (let i = 0; i < GameDataManager.recentGameIds.length && result.length < limit; i++) {
      const game = GameDataManager.getGameById(gameEntryForMode(GameDataManager.recentGameIds[i]));
      if (game !== undefined && !result.some((entry: GameInfo) => entry.id === game.id)) { result.push(game); }
    }
    return result;
  }

  /** 全部已玩游戏按最近开局时间降序排列，时间相同或未知时保留原最近顺序。 */
  static getPlayHistory(): PlayedGameRecord[] {
    const orderedIds: string[] = GameDataManager.recentGameIds.slice();
    for (let i = 0; i < GameDataManager.playedGameIds.length; i++) {
      const id: string = GameDataManager.playedGameIds[i];
      if (!orderedIds.includes(id)) { orderedIds.push(id); }
    }
    const result: PlayedGameRecord[] = [];
    for (let i = 0; i < orderedIds.length; i++) {
      const game: GameInfo | undefined = GameDataManager.getGameById(gameEntryForMode(orderedIds[i]));
      if (game !== undefined && !result.some((record: PlayedGameRecord) => record.game.id === game.id)) {
        const lastPlayedAt: number = GameDataManager.lastPlayed(game.id);
        result.push(new PlayedGameRecord(game, lastPlayedAt));
      }
    }
    return result.sort((a: PlayedGameRecord, b: PlayedGameRecord): number => {
      const timeDifference: number = b.lastPlayedAt - a.lastPlayedAt;
      if (timeDifference !== 0) { return timeDifference; }
      return orderedIds.findIndex((id: string) => gameEntryForMode(id) === a.game.id) - orderedIds.findIndex((id: string) => gameEntryForMode(id) === b.game.id);
    });
  }

  static getPlayedGameCount(): number {
    return new Set<string>(GameDataManager.playedGameIds.map((id: string) => gameEntryForMode(id))
      .filter((id: string): boolean => isGameAvailable(id))).size;
  }

  /** 获取设置项，不存在时返回默认值 */
  static getSetting(key: string, defaultValue: boolean): boolean {
    const val = GameDataManager.settings[key];
    return typeof val === 'boolean' ? val : defaultValue;
  }

  static getTextSetting(key: string, defaultValue: string): string {
    const val = GameDataManager.settings[key];
    return typeof val === 'string' ? val : defaultValue;
  }

  static getThemeMode(): string {
    const value = GameDataManager.getTextSetting('themeMode', 'system');
    return value === 'light' || value === 'dark' ? value : 'system';
  }

  static getDefaultDifficulty(): GameDifficulty {
    return GameDataManager.parseDifficulty(GameDataManager.getTextSetting('defaultDifficulty', 'normal'));
  }

  private static parseDifficulty(value: string): GameDifficulty {
    if (value === GameDifficulty.EASY) { return GameDifficulty.EASY; }
    if (value === GameDifficulty.HARD) { return GameDifficulty.HARD; }
    return GameDifficulty.NORMAL;
  }

  /** 仅在进入游戏时读取；重开当前对局保持当前难度。 */
  static getInitialDifficulty(gameId: string): GameDifficulty {
    const fallback: GameDifficulty = GameDataManager.getDefaultDifficulty();
    if (!GameDataManager.getSetting('rememberDifficulty', false)) { return fallback; }
    const value: string = GameDataManager.getTextSetting('difficulty_' + gameId, fallback);
    if (value === GameDifficulty.EASY || value === GameDifficulty.NORMAL || value === GameDifficulty.HARD) {
      return GameDataManager.parseDifficulty(value);
    }
    return fallback;
  }

  static rememberGameDifficulty(gameId: string, difficulty: GameDifficulty): void {
    if (GameDataManager.getSetting('rememberDifficulty', false)) {
      GameDataManager.setTextSetting('difficulty_' + gameId, difficulty);
    }
  }

  static getModeScore(mode: string, difficulty: string): number {
    return GameDataManager.modeRecords[mode + ':' + difficulty + ':score'] ?? 0;
  }
  static getModeTime(mode: string, difficulty: string): number {
    return GameDataManager.modeRecords[mode + ':' + difficulty + ':time'] ?? 0;
  }
  static getBestCount(id: string, difficulty: GameDifficulty): number {
    return GameDataManager.modeRecords[id + ':' + difficulty + ':count'] ?? 0;
  }
  static getUnclassifiedScore(id: string): number {
    return GameDataManager.modeRecords[id + ':unclassified:score'] ?? GameDataManager.archivedModeScore(id);
  }
  static recordBestCount(id: string, difficulty: GameDifficulty, count: number, incomingUnclassifiedScore: number = 0): void {
    // Freeze the old total before a new scoped result can improve the all-time score.
    const oldKey: string = id + ':unclassified:score';
    GameDataManager.modeRecords[oldKey] = Math.max(GameDataManager.getUnclassifiedScore(id), incomingUnclassifiedScore);
    if (count > 0) {
      const best: number = GameDataManager.getBestCount(id, difficulty);
      GameDataManager.modeRecords[id + ':' + difficulty + ':count'] = best === 0 ? count : Math.min(best, count);
    }
    GameDataManager.modeRecordsDirty = true;
    GameDataManager.persistence.schedule();
  }
  static archivedModeScore(mode: string): number {
    const game: GameInfo | undefined = GameDataManager.catalog.find((item: GameInfo) => item.id === mode);
    if (game !== undefined) { return game.highScore; }
    return GameDataManager.archivedHighScores[mode] ?? 0;
  }
  static recordMode(mode: string, difficulty: string, score: number, elapsedMs: number = 0): void {
    if (!Number.isFinite(score) || score < 0 || score > 1000000000) { return; }
    const safeScore: number = Math.floor(score);
    const key: string = mode + ':' + difficulty;
    GameDataManager.modeRecords[key + ':score'] = Math.max(safeScore, GameDataManager.getModeScore(mode, difficulty));
    if (Number.isFinite(elapsedMs) && elapsedMs > 0 && elapsedMs <= 1000000000) {
      const safeElapsed: number = Math.floor(elapsedMs);
      const best: number = GameDataManager.getModeTime(mode, difficulty);
      GameDataManager.modeRecords[key + ':time'] = best === 0 ? safeElapsed : Math.min(best, safeElapsed);
    }
    GameDataManager.modeRecordsDirty = true;
    GameDataManager.persistence.schedule();
  }

  static setTextSetting(key: string, value: string): void {
    if (GameDataManager.settings[key] === value) { return; }
    GameDataManager.settings[key] = value;
    GameDataManager.persistence.flushNow(true);
  }

  static getSoundVolume(): number {
    const value: boolean | string | number | undefined = GameDataManager.settings.soundVolume;
    return typeof value === 'number' ? GameSound.normalizeVolume(value) : GameSound.DEFAULT_VOLUME;
  }

  /** 滑动时立即生效并合并落盘；结束交互时同步提交。 */
  static setSoundVolume(value: number, commit: boolean = false): void {
    if (!Number.isFinite(value)) { return; }
    const volume: number = GameSound.normalizeVolume(value);
    if (GameDataManager.settings.soundVolume !== volume) {
      GameDataManager.settings.soundVolume = volume;
      gameSound.setVolume(volume);
      GameDataManager.persistence.schedule();
    }
    if (commit) { GameDataManager.flushNow(); }
  }

  /** 仅恢复偏好设置，保留战绩。页面需同时应用恢复后的主题。 */
  static resetSettings(): void {
    GameDataManager.settings = {
      'hapticsEnabled': true, 'soundEnabled': true, 'soundVolume': GameSound.DEFAULT_VOLUME, 'themeMode': 'system', 'defaultDifficulty': 'normal',
      'rememberDifficulty': false, 'confirmExitEnabled': true
    };
    gameSound.setEnabled(true);
    gameSound.setVolume(GameSound.DEFAULT_VOLUME);
    GameDataManager.persistence.flushNow(true);
  }

  /** 清空战绩和最近游玩列表，保留用户设置。调用前由设置页确认。 */
  static clearPlayData(): void {
    // 用户明确清空战绩时才允许替换读取失败的战绩字段；偏好设置继续保留。
    [KEY_HIGH_SCORES, KEY_MODE_RECORDS, KEY_PLAY_TIMES, KEY_GAME_STARTS, KEY_PLAYED_GAMES,
      KEY_RECENT_GAMES, KEY_LAST_PLAYED_AT, KEY_SAVED_2048, KEY_SAVED_SUDOKU, KEY_SAVED_GAMES, KEY_PLAY_DATES,
      KEY_DAILY_CHALLENGES].forEach((key: string) => {
      GameDataManager.persistence.allowOverwrite(key);
    });
    GameDataManager.modeRecords = {};
    GameDataManager.modeRecordsDirty = true;
    for (let i = 0; i < GameDataManager.catalog.length; i++) {
      GameDataManager.catalog[i].highScore = 0;
      GameDataManager.catalog[i].playTimeMs = 0;
    }
    const archivedScoreKeys: string[] = Object.keys(GameDataManager.archivedHighScores);
    for (let i = 0; i < archivedScoreKeys.length; i++) {
      GameDataManager.archivedHighScores[archivedScoreKeys[i]] = 0;
    }
    const archivedTimeKeys: string[] = Object.keys(GameDataManager.archivedPlayTimesMs);
    for (let i = 0; i < archivedTimeKeys.length; i++) {
      GameDataManager.archivedPlayTimesMs[archivedTimeKeys[i]] = 0;
    }
    GameDataManager.recentGameIds = [];
    GameDataManager.playedGameIds = [];
    GameDataManager.gameStarts = {};
    GameDataManager.gameStartsDirty = true;
    GameDataManager.playDates = [];
    GameDataManager.playDatesDirty = true;
    GameDataManager.dailyChallenges = {};
    GameDataManager.dailyChallengesDirty = true;
    GameDataManager.lastPlayedAtByGame = {};
    GameDataManager.saved2048 = '';
    GameDataManager.savedSudoku = '';
    GameDataManager.savedGames = {};
    GameDataManager.savedGamesDirty = true;
    GameDataManager.savedGameRevision++;
    GameDataManager.persistence.flushNow(true);
  }

  /** 设置开关立即同步刷盘，避免快速结束进程时丢失。 */
  static setSetting(key: string, value: boolean): void {
    if (GameDataManager.settings[key] === value) { return; }
    GameDataManager.settings[key] = value;
    if (key === 'soundEnabled') { gameSound.setEnabled(value); }
    GameDataManager.persistence.flushNow(true);
  }
}
