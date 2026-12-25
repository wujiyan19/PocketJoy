import { Context } from '@kit.AbilityKit';
import { intl } from '@kit.LocalizationKit';
import { GAME_CATEGORIES, GameInfo } from '../../common/GameConstants';
import { resolveString } from '../../common/I18nUtils';

const PINYIN_COLLATOR: intl.Collator = new intl.Collator('zh-CN', { usage: 'sort', collation: 'pinyin' });
const NEW_GAME_IDS: string[] = ['fruitslice', 'xiangqi', 'melody', 'screwout', 'blackhole', 'drift', 'buscolor', 'picturepuzzle'];

const GAME_ALIASES: Record<string, string> = {
  '2048': '2048 hecheng shuzi',
  'airhockey': 'kongqiqugun kqqg bingqiu',
  'arithmetic': 'kousuan ks shuxue suanshu math',
  'arrowclear': 'jiantouxiaochu jtxc',
  'blackhole': 'heidong hd tunshi',
  'blockfit': 'fangkuai fk pindie',
  'brickbreaker': 'dazhuankuai dzk breakout',
  'bubbleshooter': 'caipao cp paopaolong ppl',
  'buscolor': 'gongjiao gj paiche',
  'chess': 'guojixiangqi gjxq chess',
  'drift': 'piaoyi py saiche',
  'fisheat': 'dayuchixiaoyu dycxy fish',
  'fishing': 'diaoyu dy',
  'flappy': 'feixiang fx xiaoniao',
  'flood': 'ranseshui rss tianse',
  'freecell': 'kongdangjielong kdjl freecell',
  'fruitmerge': 'hechengdaxigua hcdxg shuiguo',
  'fruitslice': 'qieshuiguo qsg shuiguo',
  'grapple': 'gouzhua gz feisuo',
  'groupclear': 'xiaoxiao xx dianxiao',
  'guessnumber': 'caishuzi csz',
  'hanoi': 'hannuota hnt',
  'hillclimb': 'pashanche psc',
  'klotski': 'huarongdao hrd',
  'lights': 'diandeng dd guandeng',
  'linktiles': 'lianliankan llk',
  'mahjongsolitaire': 'majianglianliankan mjllk',
  'match3': 'sanxiao sx xiaoxiaole xxl',
  'maze': 'migong mg',
  'melody': 'xuanlv xl yinyue',
  'memorycard': 'jiyifanpai jyfp fanpai',
  'memorysequence': 'shunxujiyi sxjy',
  'minesweeper': 'saolei sl mine',
  'nonogram': 'shuzhi sz',
  'parkingjam': 'nuoche nc tingche',
  'peg': 'kongmingqi kmq tiaozhu',
  'picturepuzzle': 'pintu pt',
  'pingpong': 'pingpangqiu ppq',
  'platformer': 'tiaoyue ty chuangguan',
  'reaction': 'fanying fy ceshi',
  'rhythm': 'jiezou jz yinyue',
  'rollingball': 'gunqiu gq',
  'runner': 'paoku pk',
  'schulte': 'shuerte set fangge',
  'screwout': 'ningluosi nls luosi',
  'shooter': 'feiji fj sheji',
  'slidepuzzle': 'huadongpintu hdpt shuzihuarongdao',
  'snake': 'tanchishe tcs snake',
  'sokoban': 'tuixiangzi txz sokoban',
  'solitaire': 'zhipai zp jielong',
  'spider': 'zhizhuzhipai zzzp spider',
  'sudoku': 'shudu sd sudoku',
  'survival': 'shengcun sc',
  'tanks': 'tanke tk',
  'tetris': 'luokuaidiexiao lkdx luokuai fangkuai stack drop',
  'tilestack': 'duidie dd yangleyang',
  'untangle': 'jiexian jx chao',
  'watersort': 'daoshui ds shiguan',
  'whackmole': 'linjiankuaipai ljkp didong kuaipai meadow pop sprite',
  'xiangqi': 'xiangqi xq zhongguoxiangqi'
};

interface SearchEntry {
  game: GameInfo;
  name: string;
  nameLower: string;
  descriptionLower: string;
  aliasLower: string;
}

/** 首页每次取到新的公开目录时，按当前显示语言建立可复用的筛选数据。 */
export class HomeCatalog {
  private entries: SearchEntry[] = [];
  categoryCounts: number[] = new Array<number>(GAME_CATEGORIES.length).fill(0);
  featured: GameInfo[] = [];
  total: number = 0;

  constructor(games: GameInfo[] = [], context?: Context) {
    this.total = games.length;
    for (const game of games) {
      const name: string = resolveString(game.name, context);
      const alias: string = GAME_ALIASES[game.id] ?? '';
      const searchableId: string = (game.id === 'tetris' || game.id === 'whackmole') ? '' : game.id;
      this.entries.push({ game: game, name: name, nameLower: name.toLowerCase(),
        descriptionLower: resolveString(game.description, context).toLowerCase(),
        aliasLower: (searchableId + ' ' + alias).toLowerCase() });
      this.categoryCounts[GAME_CATEGORIES.indexOf(game.category)]++;
      if (NEW_GAME_IDS.includes(game.id)) { this.featured.push(game); }
    }
    this.entries.sort((left: SearchEntry, right: SearchEntry): number => PINYIN_COLLATOR.compare(left.name, right.name));
  }

  search(category: number, text: string): GameInfo[] {
    const keyword: string = text.trim().toLowerCase();
    return this.entries.filter((entry: SearchEntry): boolean =>
      (category === -1 || entry.game.category === GAME_CATEGORIES[category]) &&
      (entry.nameLower.includes(keyword) || entry.descriptionLower.includes(keyword) || entry.aliasLower.includes(keyword)))
      .map((entry: SearchEntry): GameInfo => entry.game);
  }
}
