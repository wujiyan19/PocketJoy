import { GameDataManager } from '../model/GameData';

/** Reusable local auto-save helper built on existing continuation snapshots. */
export class LocalGameSave {
  static canSaveLocally(gameId: string): boolean {
    return gameId.length > 0 && gameId !== 'reaction' && GameDataManager.getGameById(gameId) !== undefined;
  }

  static persist(gameId: string, hasProgress: boolean, finished: boolean, revision: number,
    resumePending: boolean, exportFn: () => string, flush: boolean = false): void {
    if (resumePending || revision !== GameDataManager.getSavedGameRevision() ||
      !LocalGameSave.canSaveLocally(gameId)) {
      return;
    }
    if (finished || !hasProgress) {
      if (GameDataManager.getSavedGame(gameId).length > 0) {
        GameDataManager.setSavedGame(gameId, '');
      }
    } else {
      GameDataManager.setSavedGame(gameId, exportFn());
    }
    if (flush) {
      GameDataManager.flushNow();
    }
  }

  static clear(gameId: string, revision: number): void {
    if (revision !== GameDataManager.getSavedGameRevision() || !LocalGameSave.canSaveLocally(gameId)) {
      return;
    }
    if (GameDataManager.getSavedGame(gameId).length > 0) {
      GameDataManager.setSavedGame(gameId, '');
    }
  }
}
