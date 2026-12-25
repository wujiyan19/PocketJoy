import { ExpansionPieceKind } from '../model/game/ExpansionStateCodes';
/** Generated resource selectors; active expansion entries only. */
import { ExpansionPiece } from '../model/game/ExpansionState';

export class ExpansionArt {
  static board(id: string): Resource {
    if (id === 'blockfit') { return $r('app.media.exp_board_blockfit'); }
    if (id === 'tilestack') { return $r('app.media.exp_board_tilestack'); }
    if (id === 'bubbleshooter') { return $r('app.media.exp_board_bubbleshooter'); }
    if (id === 'fruitmerge') { return $r('app.media.exp_board_fruitmerge'); }
    if (id === 'watersort') { return $r('app.media.exp_board_watersort'); }
    if (id === 'arrowclear') { return $r('app.media.exp_board_arrowclear'); }
    if (id === 'screwout') { return $r('app.media.exp_board_screwout'); }
    if (id === 'parkingjam') { return $r('app.media.exp_board_parkingjam'); }
    if (id === 'runner') { return $r('app.media.exp_board_runner'); }
    if (id === 'blackhole') { return $r('app.media.exp_board_blackhole'); }
    if (id === 'fisheat') { return $r('app.media.exp_board_fisheat'); }
    if (id === 'sokoban') { return $r('app.media.exp_board_sokoban'); }
    if (id === 'solitaire') { return $r('app.media.exp_board_solitaire'); }
    if (id === 'rhythm') { return $r('app.media.exp_board_rhythm'); }
    if (id === 'linktiles') { return $r('app.media.exp_board_linktiles'); }
    if (id === 'mahjongsolitaire') { return $r('app.media.exp_board_mahjongsolitaire'); }
    if (id === 'groupclear') { return $r('app.media.exp_board_groupclear'); }
    if (id === 'buscolor') { return $r('app.media.exp_board_buscolor'); }
    if (id === 'untangle') { return $r('app.media.exp_board_untangle'); }
    if (id === 'platformer') { return $r('app.media.exp_board_platformer'); }
    if (id === 'grapple') { return $r('app.media.exp_board_grapple'); }
    if (id === 'flappy') { return $r('app.media.exp_board_flappy'); }
    if (id === 'fruitslice') { return $r('app.media.exp_board_fruitslice'); }
    if (id === 'rollingball') { return $r('app.media.exp_board_rollingball'); }
    if (id === 'shooter') { return $r('app.media.exp_board_shooter'); }
    if (id === 'tanks') { return $r('app.media.exp_board_tanks'); }
    if (id === 'survival') { return $r('app.media.exp_board_survival'); }
    if (id === 'pingpong') { return $r('app.media.exp_board_pingpong'); }
    if (id === 'drift') { return $r('app.media.exp_board_drift'); }
    if (id === 'hillclimb') { return $r('app.media.exp_board_hillclimb'); }
    if (id === 'airhockey') { return $r('app.media.exp_board_airhockey'); }
    if (id === 'xiangqi') { return $r('app.media.exp_board_xiangqi'); }
    if (id === 'chess') { return $r('app.media.exp_board_chess'); }
    if (id === 'spider') { return $r('app.media.exp_board_spider'); }
    if (id === 'freecell') { return $r('app.media.exp_board_freecell'); }
    if (id === 'picturepuzzle') { return $r('app.media.exp_board_picturepuzzle'); }
    if (id === 'beatjump') { return $r('app.media.exp_board_beatjump'); }
    if (id === 'melody') { return $r('app.media.exp_board_melody'); }
    if (id === 'fishing') { return $r('app.media.exp_board_fishing'); }
    return $r('app.media.exp_board_blockfit');
  }
  static water(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_water_0'), $r('app.media.exp_water_1'), $r('app.media.exp_water_2'), $r('app.media.exp_water_3'), $r('app.media.exp_water_4'), $r('app.media.exp_water_5')];
    return images[Math.max(0, Math.min(5, Math.floor(value)))];
  }
  static arrow(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_arrow_0'), $r('app.media.exp_arrow_1'), $r('app.media.exp_arrow_2'), $r('app.media.exp_arrow_3')];
    return images[Math.max(0, Math.min(3, Math.floor(value)))];
  }
  static tile(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_tile_0'), $r('app.media.exp_tile_1'), $r('app.media.exp_tile_2'), $r('app.media.exp_tile_3'), $r('app.media.exp_tile_4'), $r('app.media.exp_tile_5')];
    return images[Math.max(0, Math.min(5, Math.floor(value)))];
  }
  static block(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_block_0'), $r('app.media.exp_block_1'), $r('app.media.exp_block_2'), $r('app.media.exp_block_3'), $r('app.media.exp_block_4'), $r('app.media.exp_block_5')];
    return images[Math.max(0, Math.min(5, Math.floor(value)))];
  }
  static bubble(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_bubble_0'), $r('app.media.exp_bubble_1'), $r('app.media.exp_bubble_2'), $r('app.media.exp_bubble_3'), $r('app.media.exp_bubble_4'), $r('app.media.exp_bubble_5')];
    return images[Math.max(0, Math.min(5, Math.floor(value)))];
  }
  static fruit(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_fruit_0'), $r('app.media.exp_fruit_1'), $r('app.media.exp_fruit_2'), $r('app.media.exp_fruit_3'), $r('app.media.exp_fruit_4'), $r('app.media.exp_fruit_5'), $r('app.media.exp_fruit_6'), $r('app.media.exp_fruit_7'), $r('app.media.exp_fruit_8'), $r('app.media.exp_fruit_9')];
    return images[Math.max(0, Math.min(9, Math.floor(value)))];
  }
  static object(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_object_0'), $r('app.media.exp_object_1'), $r('app.media.exp_object_2'), $r('app.media.exp_object_3'), $r('app.media.exp_object_4'), $r('app.media.exp_object_5'), $r('app.media.exp_object_6'), $r('app.media.exp_object_7'), $r('app.media.exp_object_8')];
    return images[Math.max(0, Math.min(8, Math.floor(value)))];
  }
  static fish(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_fish_0'), $r('app.media.exp_fish_1'), $r('app.media.exp_fish_2'), $r('app.media.exp_fish_3'), $r('app.media.exp_fish_4'), $r('app.media.exp_fish_5')];
    return images[Math.max(0, Math.min(5, Math.floor(value)))];
  }
  static bus(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_bus_0'), $r('app.media.exp_bus_1'), $r('app.media.exp_bus_2'), $r('app.media.exp_bus_3'), $r('app.media.exp_bus_4'), $r('app.media.exp_bus_5')];
    return images[Math.max(0, Math.min(5, Math.floor(value)))];
  }
  static car(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_car_0'), $r('app.media.exp_car_1'), $r('app.media.exp_car_2'), $r('app.media.exp_car_3'), $r('app.media.exp_car_4'), $r('app.media.exp_car_5')];
    return images[Math.max(0, Math.min(5, Math.floor(value)))];
  }
  static person(value: number): Resource {
    const images: Resource[] = [$r('app.media.exp_person_0'), $r('app.media.exp_person_1'), $r('app.media.exp_person_2'), $r('app.media.exp_person_3'), $r('app.media.exp_person_4'), $r('app.media.exp_person_5')];
    return images[Math.max(0, Math.min(5, Math.floor(value)))];
  }
  static chess(piece: number): Resource {
    const light: Resource[] = [$r('app.media.exp_chess_0_0'), $r('app.media.exp_chess_0_1'), $r('app.media.exp_chess_0_2'), $r('app.media.exp_chess_0_3'), $r('app.media.exp_chess_0_4'), $r('app.media.exp_chess_0_5')];
    const dark: Resource[] = [$r('app.media.exp_chess_1_0'), $r('app.media.exp_chess_1_1'), $r('app.media.exp_chess_1_2'), $r('app.media.exp_chess_1_3'), $r('app.media.exp_chess_1_4'), $r('app.media.exp_chess_1_5')];
    return (piece > 10 ? dark : light)[Math.max(0, Math.min(5, piece % 10 - 1))];
  }
  static piece(id: string, p: ExpansionPiece): Resource {
    if (id === 'fruitmerge') { return ExpansionArt.fruit(p.color); }
    if (id === 'fisheat') { return ExpansionArt.fish(p.kind === 10 ? 0 : (p.color + 1) % 6); }
    if (id === 'bubbleshooter') { return ExpansionArt.bubble(p.color - 1); }
    if (p.kind === 6) { return $r('app.media.exp_runner'); }
    if (p.kind === 7) { return p.color === 1 ? $r('app.media.exp_coin') : $r('app.media.exp_barrier'); }
    if (p.kind === 8) { return $r('app.media.exp_hole'); }
    if (p.kind === 9) { return ExpansionArt.object((p.color - 1) % 6); }
    if (p.kind === 18) { return $r('app.media.exp_note'); }
    if (p.kind === ExpansionPieceKind.Actor) { return id === 'shooter' ? $r('app.media.exp_plane') : id === 'tanks' ? $r('app.media.exp_tank') : id === 'flappy' ? $r('app.media.exp_bird') : $r('app.media.exp_robot'); }
    if (p.kind === ExpansionPieceKind.Platform || p.kind === ExpansionPieceKind.Wall) { return $r('app.media.exp_platform'); }
    if (p.kind === ExpansionPieceKind.Goal) { return $r('app.media.exp_flag'); }
    if (p.kind === ExpansionPieceKind.Anchor) { return $r('app.media.exp_anchor'); }
    if (p.kind === ExpansionPieceKind.Fruit) { return ExpansionArt.fruit([0, 3, 4, 5, 6, 1][Math.max(0, (p.color - 1) % 6)]); }
    if (p.kind === ExpansionPieceKind.Hazard) { return $r('app.media.exp_bomb'); }
    if (p.kind === 58) { return $r('app.media.exp_ball'); }
    if (p.kind === ExpansionPieceKind.Ball) { return id === 'airhockey' ? $r('app.media.exp_puck') : $r('app.media.exp_ball'); }
    if (p.kind === ExpansionPieceKind.Enemy) { return id === 'tanks' ? $r('app.media.exp_tank') : $r('app.media.exp_enemy'); }
    if (p.kind === ExpansionPieceKind.Projectile) { return $r('app.media.exp_bullet'); }
    if (p.kind === ExpansionPieceKind.Vehicle) { return ExpansionArt.car(id === 'drift' ? 0 : 3); }
    if (p.kind === ExpansionPieceKind.Paddle) { return id === 'airhockey' ? $r('app.media.exp_striker') : $r('app.media.exp_paddle'); }
    return ExpansionArt.tile(Math.max(0, p.color - 1) % 6);
  }
}
