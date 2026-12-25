/** Offline achievement evaluation derived purely from persisted local stats. */
export class AchievementItem {
  id: string;
  title: Resource;
  desc: Resource;
  unlocked: boolean;
  progress: number;
  target: number;

  constructor(id: string, title: Resource, desc: Resource, progress: number, target: number) {
    this.id = id;
    this.title = title;
    this.desc = desc;
    this.target = target;
    this.progress = Math.min(target, Math.max(0, progress));
    this.unlocked = progress >= target;
  }
}

export function computeAchievements(playedGames: number, totalGames: number, totalStarts: number,
  totalPlayTimeMs: number, streakDays: number): AchievementItem[] {
  const halfTarget: number = Math.max(1, Math.min(30, Math.floor(totalGames / 2)));
  const allTarget: number = Math.max(1, totalGames);
  const playedMinutes: number = Math.floor(totalPlayTimeMs / 60000);
  return [
    new AchievementItem('first_play', $r('app.string.ach_first_play_title'), $r('app.string.ach_first_play_desc'),
      totalStarts > 0 || playedGames > 0 ? 1 : 0, 1),
    new AchievementItem('explorer_10', $r('app.string.ach_explorer_10_title'), $r('app.string.ach_explorer_10_desc'),
      playedGames, 10),
    new AchievementItem('collector_30', $r('app.string.ach_collector_30_title'), $r('app.string.ach_collector_30_desc'),
      playedGames, halfTarget),
    new AchievementItem('master_60', $r('app.string.ach_master_60_title'), $r('app.string.ach_master_60_desc'),
      playedGames, allTarget),
    new AchievementItem('starts_50', $r('app.string.ach_starts_50_title'), $r('app.string.ach_starts_50_desc'),
      totalStarts, 50),
    new AchievementItem('hour_player', $r('app.string.ach_hour_player_title'), $r('app.string.ach_hour_player_desc'),
      playedMinutes, 60),
    new AchievementItem('streak_3', $r('app.string.ach_streak_3_title'), $r('app.string.ach_streak_3_desc'),
      streakDays, 3),
    new AchievementItem('streak_7', $r('app.string.ach_streak_7_title'), $r('app.string.ach_streak_7_desc'),
      streakDays, 7)
  ];
}
