import { GameCategory, GameInfo } from '../common/GameConstants';

// Active expansion entries and merged sub-modes (39 playable modes).
export const EXPANSION_IDS: string[] = ['blockfit', 'tilestack', 'bubbleshooter', 'fruitmerge', 'watersort', 'arrowclear', 'screwout', 'parkingjam', 'runner', 'blackhole', 'fisheat', 'sokoban', 'solitaire', 'rhythm', 'linktiles', 'mahjongsolitaire', 'groupclear', 'buscolor', 'untangle', 'platformer', 'grapple', 'flappy', 'fruitslice', 'rollingball', 'shooter', 'tanks', 'survival', 'pingpong', 'drift', 'hillclimb', 'airhockey', 'xiangqi', 'chess', 'spider', 'freecell', 'picturepuzzle', 'beatjump', 'melody', 'fishing'];

export function expansionGames(): GameInfo[] {
  return [
    { id: 'blockfit', name: $r('app.string.game_blockfit_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_blockfit'), description: $r('app.string.game_blockfit_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'tilestack', name: $r('app.string.game_tilestack_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_tilestack'), description: $r('app.string.game_tilestack_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'bubbleshooter', name: $r('app.string.game_bubbleshooter_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_bubbleshooter'), description: $r('app.string.game_bubbleshooter_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'fruitmerge', name: $r('app.string.game_fruitmerge_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_fruitmerge'), description: $r('app.string.game_fruitmerge_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'watersort', name: $r('app.string.game_watersort_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_watersort'), description: $r('app.string.game_watersort_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'arrowclear', name: $r('app.string.game_arrowclear_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_arrowclear'), description: $r('app.string.game_arrowclear_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'screwout', name: $r('app.string.game_screwout_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_screwout'), description: $r('app.string.game_screwout_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'parkingjam', name: $r('app.string.game_parkingjam_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_parkingjam'), description: $r('app.string.game_parkingjam_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'runner', name: $r('app.string.game_runner_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_runner'), description: $r('app.string.game_runner_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'blackhole', name: $r('app.string.game_blackhole_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_blackhole'), description: $r('app.string.game_blackhole_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'fisheat', name: $r('app.string.game_fisheat_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_fisheat'), description: $r('app.string.game_fisheat_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'sokoban', name: $r('app.string.game_sokoban_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_sokoban'), description: $r('app.string.game_sokoban_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'solitaire', name: $r('app.string.game_solitaire_name'), category: GameCategory.BOARD,
      icon: $r('app.media.game_solitaire'), description: $r('app.string.game_solitaire_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'rhythm', name: $r('app.string.game_rhythm_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_rhythm'), description: $r('app.string.game_rhythm_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'linktiles', name: $r('app.string.game_linktiles_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_linktiles'), description: $r('app.string.game_linktiles_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'mahjongsolitaire', name: $r('app.string.game_mahjongsolitaire_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_mahjongsolitaire'), description: $r('app.string.game_mahjongsolitaire_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'groupclear', name: $r('app.string.game_groupclear_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_groupclear'), description: $r('app.string.game_groupclear_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'buscolor', name: $r('app.string.game_buscolor_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_buscolor'), description: $r('app.string.game_buscolor_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'untangle', name: $r('app.string.game_untangle_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_untangle'), description: $r('app.string.game_untangle_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'platformer', name: $r('app.string.game_platformer_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_platformer'), description: $r('app.string.game_platformer_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'grapple', name: $r('app.string.game_grapple_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_grapple'), description: $r('app.string.game_grapple_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'flappy', name: $r('app.string.game_flappy_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_flappy'), description: $r('app.string.game_flappy_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'fruitslice', name: $r('app.string.game_fruitslice_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_fruitslice'), description: $r('app.string.game_fruitslice_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'rollingball', name: $r('app.string.game_rollingball_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_rollingball'), description: $r('app.string.game_rollingball_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'shooter', name: $r('app.string.game_shooter_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_shooter'), description: $r('app.string.game_shooter_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'tanks', name: $r('app.string.game_tanks_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_tanks'), description: $r('app.string.game_tanks_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'survival', name: $r('app.string.game_survival_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_survival'), description: $r('app.string.game_survival_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'pingpong', name: $r('app.string.game_pingpong_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_pingpong'), description: $r('app.string.game_pingpong_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'drift', name: $r('app.string.game_drift_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_drift'), description: $r('app.string.game_drift_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'hillclimb', name: $r('app.string.game_hillclimb_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_hillclimb'), description: $r('app.string.game_hillclimb_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'airhockey', name: $r('app.string.game_airhockey_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_airhockey'), description: $r('app.string.game_airhockey_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'xiangqi', name: $r('app.string.game_xiangqi_name'), category: GameCategory.BOARD,
      icon: $r('app.media.game_xiangqi'), description: $r('app.string.game_xiangqi_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'chess', name: $r('app.string.game_chess_name'), category: GameCategory.BOARD,
      icon: $r('app.media.game_chess'), description: $r('app.string.game_chess_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'spider', name: $r('app.string.game_spider_name'), category: GameCategory.BOARD,
      icon: $r('app.media.game_spider'), description: $r('app.string.game_spider_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'freecell', name: $r('app.string.game_freecell_name'), category: GameCategory.BOARD,
      icon: $r('app.media.game_freecell'), description: $r('app.string.game_freecell_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'picturepuzzle', name: $r('app.string.game_picturepuzzle_name'), category: GameCategory.PUZZLE,
      icon: $r('app.media.game_picturepuzzle'), description: $r('app.string.game_picturepuzzle_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'beatjump', name: $r('app.string.game_beatjump_name'), category: GameCategory.REACTION,
      icon: $r('app.media.game_beatjump'), description: $r('app.string.game_beatjump_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'melody', name: $r('app.string.game_melody_name'), category: GameCategory.MEMORY,
      icon: $r('app.media.game_melody'), description: $r('app.string.game_melody_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') },
    { id: 'fishing', name: $r('app.string.game_fishing_name'), category: GameCategory.CLASSIC,
      icon: $r('app.media.game_fishing'), description: $r('app.string.game_fishing_desc'),
      highScore: 0, playTimeMs: 0, scoreLabel: $r('app.string.collection_score') }
  ];
}

export function expansionRules(id: string): Resource {
  if (id === 'blockfit') { return $r('app.string.game_blockfit_rules'); }
  if (id === 'tilestack') { return $r('app.string.game_tilestack_rules'); }
  if (id === 'bubbleshooter') { return $r('app.string.game_bubbleshooter_rules'); }
  if (id === 'fruitmerge') { return $r('app.string.game_fruitmerge_rules'); }
  if (id === 'watersort') { return $r('app.string.game_watersort_rules'); }
  if (id === 'arrowclear') { return $r('app.string.game_arrowclear_rules'); }
  if (id === 'screwout') { return $r('app.string.game_screwout_rules'); }
  if (id === 'parkingjam') { return $r('app.string.game_parkingjam_rules'); }
  if (id === 'runner') { return $r('app.string.game_runner_rules'); }
  if (id === 'blackhole') { return $r('app.string.game_blackhole_rules'); }
  if (id === 'fisheat') { return $r('app.string.game_fisheat_rules'); }
  if (id === 'sokoban') { return $r('app.string.game_sokoban_rules'); }
  if (id === 'solitaire') { return $r('app.string.game_solitaire_rules'); }
  if (id === 'rhythm') { return $r('app.string.game_rhythm_rules'); }
  if (id === 'linktiles') { return $r('app.string.game_linktiles_rules'); }
  if (id === 'mahjongsolitaire') { return $r('app.string.game_mahjongsolitaire_rules'); }
  if (id === 'groupclear') { return $r('app.string.game_groupclear_rules'); }
  if (id === 'buscolor') { return $r('app.string.game_buscolor_rules'); }
  if (id === 'untangle') { return $r('app.string.game_untangle_rules'); }
  if (id === 'platformer') { return $r('app.string.game_platformer_rules'); }
  if (id === 'grapple') { return $r('app.string.game_grapple_rules'); }
  if (id === 'flappy') { return $r('app.string.game_flappy_rules'); }
  if (id === 'fruitslice') { return $r('app.string.game_fruitslice_rules'); }
  if (id === 'rollingball') { return $r('app.string.game_rollingball_rules'); }
  if (id === 'shooter') { return $r('app.string.game_shooter_rules'); }
  if (id === 'tanks') { return $r('app.string.game_tanks_rules'); }
  if (id === 'survival') { return $r('app.string.game_survival_rules'); }
  if (id === 'pingpong') { return $r('app.string.game_pingpong_rules'); }
  if (id === 'drift') { return $r('app.string.game_drift_rules'); }
  if (id === 'hillclimb') { return $r('app.string.game_hillclimb_rules'); }
  if (id === 'airhockey') { return $r('app.string.game_airhockey_rules'); }
  if (id === 'xiangqi') { return $r('app.string.game_xiangqi_rules'); }
  if (id === 'chess') { return $r('app.string.game_chess_rules'); }
  if (id === 'spider') { return $r('app.string.game_spider_rules'); }
  if (id === 'freecell') { return $r('app.string.game_freecell_rules'); }
  if (id === 'picturepuzzle') { return $r('app.string.game_picturepuzzle_rules'); }
  if (id === 'beatjump') { return $r('app.string.game_beatjump_rules'); }
  if (id === 'melody') { return $r('app.string.game_melody_rules'); }
  if (id === 'fishing') { return $r('app.string.game_fishing_rules'); }
  return $r('app.string.collection_empty');
}