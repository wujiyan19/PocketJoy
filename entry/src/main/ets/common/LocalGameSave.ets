import { GameDataManager } from '../model/GameData';

export enum ExitPromptMode {
  SAVE_AND_RESUME = 0,
  NO_SAVE = 1,
  DAILY_CHALLENGE = 2
}

/** Reusable local auto-save helper built on existing continuation snapshots. */
export class LocalGameSave {
  static canSaveLocally(gameId: string): boolean {
    return gameId.length > 0 && gameId !== 'reaction' && GameDataManager.getGameById(gameId) !== undefined;
  }

  static exitPromptMode(gameId: string, isDaily: boolean, willSave: boolean): ExitPromptMode {
    if (isDaily) { return ExitPromptMode.DAILY_CHALLENGE; }
    if (willSave && LocalGameSave.canSaveLocally(gameId)) { return ExitPromptMode.SAVE_AND_RESUME; }
    return ExitPromptMode.NO_SAVE;
  }

  static exitDescription(gameId: string, isDaily: boolean, willSave: boolean): Resource {
    const mode: ExitPromptMode = LocalGameSave.exitPromptMode(gameId, isDaily, willSave);
    if (mode === ExitPromptMode.DAILY_CHALLENGE) { return $r('app.string.daily_challenge_exit_desc'); }
    if (mode === ExitPromptMode.SAVE_AND_RESUME) { return $r('app.string.save_exit_desc'); }
    return $r('app.string.exit_confirm_desc');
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
