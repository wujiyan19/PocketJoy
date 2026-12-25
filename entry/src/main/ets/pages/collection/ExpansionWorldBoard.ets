import { image } from '@kit.ImageKit';
import { ExpansionPieceKind } from '../../model/game/ExpansionStateCodes';
import { ExpansionViewModel } from '../../viewmodel/ExpansionViewModel';
import { ExpansionPiece } from '../../model/game/ExpansionState';
import { SemanticColors, FontTokens, SpacingTokens, RadiusTokens } from '../../common/DesignTokens';
import { ExpansionArt } from '../../common/ExpansionArt';
import { ExpansionBackdrop } from './ExpansionBackdrop';
import { ToyRollingStage } from '../../components/ToyRollingStage';
import { ToyDriftStage } from '../../components/ToyDriftStage';
import { grappleAnchor } from '../../model/game/ExpansionAction';
import { CanvasSpriteCache } from '../../common/CanvasSpriteCache';

const WORLD_TOUCH_ARENAS: string[] = ['flappy', 'fruitslice', 'shooter', 'tanks', 'survival', 'pingpong', 'airhockey'];

@ComponentV2
export struct ExpansionWorldBoard {
  @Param gameId: string = '';
  @Param vm: ExpansionViewModel = new ExpansionViewModel();
  @Param heightLimit: number = 460;
  @Local arenaWidth: number = 320;
  private jumpFromTouch: boolean = false;
  private hookPressedAt: number = 0;
  @Local bladePath: number[][] = [];
  @Local ballTrail: number[][] = [];
  private canvasSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private canvasContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.canvasSettings);
  private canvasReady: boolean = false;
  private sprites: CanvasSpriteCache = new CanvasSpriteCache();
  private bladeTimer: number = -1;
  private planeOffsetX: number = 0;
  private planeOffsetY: number = 0;

  @Monitor('vm.state')
  updateBallTrail(): void {
    if (this.gameId === 'fruitslice' && (this.vm.state.phase === 0 || this.vm.state.outcome !== 0)) {
      if (this.bladeTimer >= 0) { clearTimeout(this.bladeTimer); this.bladeTimer = -1; }
      if (this.bladePath.length > 0) { this.bladePath = []; }
      return;
    }
    if (this.gameId !== 'pingpong' && this.gameId !== 'airhockey') { return; }
    const ball: ExpansionPiece | undefined = this.vm.state.pieces[0];
    if (!ball || this.vm.state.phase === 0) { this.ballTrail = []; return; }
    const previous: number[] | undefined = this.ballTrail[this.ballTrail.length - 1];
    const tail: number[][] = previous && Math.hypot(previous[0] - ball.x, previous[1] - ball.y) < 45 ? this.ballTrail.slice(-3) : [];
    this.ballTrail = [...tail, [ball.x, ball.y]];
  }

  aboutToDisappear(): void {
    if (this.bladeTimer >= 0) { clearTimeout(this.bladeTimer); this.bladeTimer = -1; }
    this.sprites.releaseAll();
  }

  @Computed get hookTarget(): number {
    return this.vm.state.selected >= 0 ? this.vm.state.selected : grappleAnchor(this.vm.state)?.id ?? -1;
  }
  arenaScale(): number { return this.arenaWidth / 360; }
  maxArenaWidth(): number { return Math.max(160, Math.floor(this.heightLimit * 360 / 460)); }
  camera(): number {
    if (this.vm.state.pieces.length === 0) { return 0; }
    return ['platformer', 'grapple', 'hillclimb'].includes(this.gameId) ? Math.max(0, this.vm.state.pieces[0].x - 160) : 0;
  }
  measure(area: Area): void { const width: number = Number(area.width); if (Number.isFinite(width) && width > 0) { this.arenaWidth = width; } }
  pieceWidth(p: ExpansionPiece): number { return p.kind === ExpansionPieceKind.Platform || p.kind === ExpansionPieceKind.Wall || (p.kind === ExpansionPieceKind.Paddle && p.r === 0) ? p.w : p.r * 2; }
  pieceHeight(p: ExpansionPiece): number { return p.kind === ExpansionPieceKind.Platform || p.kind === ExpansionPieceKind.Wall || (p.kind === ExpansionPieceKind.Paddle && p.r === 0) ? p.h : p.r * 2; }
  pieceX(p: ExpansionPiece): number { return (p.kind === ExpansionPieceKind.Platform || p.kind === ExpansionPieceKind.Wall ? p.x : p.x - this.pieceWidth(p) / 2) - this.camera(); }
  pieceY(p: ExpansionPiece): number { return p.kind === ExpansionPieceKind.Platform || p.kind === ExpansionPieceKind.Wall ? p.y : p.y - this.pieceHeight(p) / 2; }
  tankHeading(p: ExpansionPiece): number {
    const target: ExpansionPiece | undefined = p.kind === ExpansionPieceKind.Enemy ? this.vm.state.pieces[0] :
      this.vm.state.pieces.filter((q: ExpansionPiece) => q.kind === ExpansionPieceKind.Enemy && q.alive)
        .sort((a: ExpansionPiece, b: ExpansionPiece) => Math.hypot(a.x - p.x, a.y - p.y) - Math.hypot(b.x - p.x, b.y - p.y))[0];
    return target ? Math.atan2(target.y - p.y, target.x - p.x) * 180 / Math.PI + 90 : 0;
  }
  hillAngle(x: number): number { return Math.atan2(this.vm.terrain(x + 8) - this.vm.terrain(x - 8), 16) * 180 / Math.PI; }

  private fillRoundRect(ctx: CanvasRenderingContext2D, x: number, y: number, w: number, h: number, r: number): void {
    const rr: number = Math.min(r, w / 2, h / 2);
    ctx.beginPath();
    ctx.moveTo(x + rr, y);
    ctx.arcTo(x + w, y, x + w, y + h, rr);
    ctx.arcTo(x + w, y + h, x, y + h, rr);
    ctx.arcTo(x, y + h, x, y, rr);
    ctx.arcTo(x, y, x + w, y, rr);
    ctx.closePath();
  }

  @Monitor('vm.state', 'arenaWidth', 'bladePath', 'ballTrail')
  drawFrame(): void {
    if (!this.canvasReady || this.gameId === 'rollingball' || this.gameId === 'drift') { return; }
    const ctx: CanvasRenderingContext2D = this.canvasContext;
    const scale: number = this.arenaScale();
    const w: number = this.arenaWidth;
    const h: number = 460 * scale;
    const host = this.getUIContext().getHostContext();
    const cam: number = this.camera();

    ctx.clearRect(0, 0, w, h);

    // Shooter scrolling backdrop
    if (this.gameId === 'shooter') {
      const bgPm: image.PixelMap | null = this.sprites.getSprite(host, ExpansionArt.board('shooter'), 256, 328);
      if (bgPm !== null) {
        const shift: number = ((this.vm.state.time * 25) % 460) * scale;
        ctx.drawImage(bgPm, 0, shift - h, w, h);
        ctx.drawImage(bgPm, 0, shift, w, h);
      }
    }

    // Flappy ground strip
    if (this.gameId === 'flappy') {
      const c1: string = this.sprites.getColor(host, SemanticColors.warning, '#ED6F21');
      const c2: string = this.sprites.getColor(host, SemanticColors.warningText, '#D97706');
      const segW: number = w / 18;
      for (let i: number = 0; i < 18; i++) {
        ctx.fillStyle = i % 2 === 0 ? c1 : c2;
        ctx.fillRect(i * segW, 454 * scale, segW + 0.5, 6 * scale);
      }
    }

    // Pingpong / Airhockey centerline & ball trail
    if (this.gameId === 'pingpong' || this.gameId === 'airhockey') {
      ctx.beginPath();
      ctx.moveTo(0, 230 * scale);
      ctx.lineTo(w, 230 * scale);
      ctx.strokeStyle = this.sprites.getColor(host,
        this.gameId === 'pingpong' ? SemanticColors.textSecondary : SemanticColors.border, '#888888');
      ctx.lineWidth = this.gameId === 'pingpong' ? 3 : 2;
      ctx.stroke();

      if (this.ballTrail.length > 1) {
        const trailColor: string = this.sprites.getColor(host, SemanticColors.primary, '#0A59F7');
        for (let i: number = 0; i < this.ballTrail.length - 1; i++) {
          ctx.save();
          ctx.globalAlpha = (i + 1) * 0.18;
          ctx.beginPath();
          ctx.moveTo(this.ballTrail[i][0] * scale, this.ballTrail[i][1] * scale);
          ctx.lineTo(this.ballTrail[i + 1][0] * scale, this.ballTrail[i + 1][1] * scale);
          ctx.strokeStyle = trailColor;
          ctx.lineWidth = 3;
          ctx.stroke();
          ctx.restore();
        }
      }
    }

    // Hillclimb terrain
    if (this.gameId === 'hillclimb') {
      ctx.beginPath();
      for (let i: number = 0; i <= 30; i++) {
        const px: number = i * 12 * scale;
        const py: number = this.vm.terrain(cam + i * 12) * scale;
        if (i === 0) { ctx.moveTo(px, py); }
        else { ctx.lineTo(px, py); }
      }
      ctx.lineTo(w, h);
      ctx.lineTo(0, h);
      ctx.closePath();
      ctx.fillStyle = this.sprites.getColor(host, $r('app.color.hill_soil'), '#7A5438');
      ctx.fill();

      ctx.beginPath();
      for (let i: number = 0; i <= 30; i++) {
        const px: number = i * 12 * scale;
        const py: number = this.vm.terrain(cam + i * 12) * scale;
        if (i === 0) { ctx.moveTo(px, py); }
        else { ctx.lineTo(px, py); }
      }
      ctx.strokeStyle = this.sprites.getColor(host, SemanticColors.success, '#64BB5C');
      ctx.lineWidth = 4;
      ctx.stroke();
    }

    const pieces: ExpansionPiece[] = this.vm.state.pieces;
    const primaryColor: string = this.sprites.getColor(host, SemanticColors.primary, '#0A59F7');
    const errorColor: string = this.sprites.getColor(host, SemanticColors.errorText, '#E84026');
    const successColor: string = this.sprites.getColor(host, SemanticColors.successText, '#38A169');
    const borderColor: string = this.sprites.getColor(host, SemanticColors.border, '#CBD5E1');
    const currentHook: number = this.hookTarget;

    for (let i: number = 0; i < pieces.length; i++) {
      const p: ExpansionPiece = pieces[i];
      if (!p.alive) { continue; }
      if (p.kind === ExpansionPieceKind.FlightGate) {
        const gatePm: image.PixelMap | null = this.sprites.getSprite(host, $r('app.media.exp_gate'), 96, 192);
        const gx: number = (p.x - p.w / 2) * scale;
        const gw: number = p.w * scale;
        const topH: number = (p.y - p.h / 2) * scale;
        const botY: number = (p.y + p.h / 2) * scale;
        const botH: number = h - botY;
        if (gatePm !== null) {
          ctx.save();
          ctx.translate(gx + gw / 2, topH / 2);
          ctx.scale(1, -1);
          ctx.drawImage(gatePm, -gw / 2, -topH / 2, gw, topH);
          ctx.restore();
          ctx.drawImage(gatePm, gx, botY, gw, botH);
        } else {
          ctx.fillStyle = successColor;
          ctx.fillRect(gx, 0, gw, topH);
          ctx.fillRect(gx, botY, gw, botH);
        }
        if (this.gameId === 'flappy') {
          ctx.fillStyle = successColor;
          ctx.fillRect(gx, topH - 7 * scale, gw, 7 * scale);
          ctx.fillRect(gx, botY, gw, 7 * scale);
        }
      } else if (this.gameId === 'hillclimb' && p.kind === ExpansionPieceKind.Vehicle) {
        const truckPm: image.PixelMap | null = this.sprites.getSprite(host, $r('app.media.exp_hill_truck'), 128, 80);
        const cx: number = (p.x - cam) * scale;
        const cy: number = p.y * scale;
        const tw: number = 52 * scale;
        const th: number = 32 * scale;
        ctx.save();
        ctx.translate(cx, cy);
        ctx.rotate(this.hillAngle(p.x) * Math.PI / 180);
        if (truckPm !== null) { ctx.drawImage(truckPm, -tw / 2, -th / 2, tw, th); }
        ctx.restore();
      } else if (this.gameId === 'pingpong' && p.kind === ExpansionPieceKind.Paddle) {
        const px: number = this.pieceX(p) * scale;
        const py: number = this.pieceY(p) * scale;
        const pw: number = this.pieceWidth(p) * scale;
        const ph: number = this.pieceHeight(p) * scale;
        this.fillRoundRect(ctx, px, py, pw, ph, p.owner === 1 ? 4 * scale : ph / 2);
        ctx.fillStyle = p.owner === 1 ? errorColor : primaryColor;
        ctx.fill();
        ctx.strokeStyle = '#FFFFFF';
        ctx.lineWidth = 1;
        ctx.stroke();
      } else if (this.gameId === 'survival' && p.kind === ExpansionPieceKind.Projectile) {
        const sx: number = (p.x - p.vx * 0.065) * scale;
        const sy: number = (p.y - p.vy * 0.065) * scale;
        const ex: number = p.x * scale;
        const ey: number = p.y * scale;
        const rim: string = this.sprites.getColor(host, $r('app.color.survival_shot_rim'), '#1E293B');
        const trail: string = this.sprites.getColor(host, $r('app.color.survival_shot_trail'), '#38BDF8');
        const core: string = this.sprites.getColor(host, $r('app.color.survival_shot_core'), '#FFFFFF');
        ctx.beginPath();
        ctx.moveTo(sx, sy);
        ctx.lineTo(ex, ey);
        ctx.strokeStyle = rim;
        ctx.lineWidth = 5 * scale;
        ctx.stroke();
        ctx.strokeStyle = trail;
        ctx.lineWidth = 3 * scale;
        ctx.stroke();
        ctx.beginPath();
        ctx.arc(ex, ey, p.r * scale, 0, Math.PI * 2);
        ctx.fillStyle = core;
        ctx.fill();
        ctx.strokeStyle = rim;
        ctx.lineWidth = 1;
        ctx.stroke();
      } else if (this.gameId === 'tanks' && p.kind === ExpansionPieceKind.Projectile) {
        const pw: number = (p.owner === 0 ? 10 : 13) * scale;
        const ph: number = (p.owner === 0 ? 14 : 13) * scale;
        this.fillRoundRect(ctx, (p.x - 6) * scale, (p.y - 7) * scale, pw, ph, p.owner === 0 ? 4 * scale : pw / 2);
        ctx.fillStyle = p.owner === 0 ? successColor : errorColor;
        ctx.fill();
        ctx.strokeStyle = '#FFFFFF';
        ctx.lineWidth = 1;
        ctx.stroke();
      } else if (this.gameId === 'shooter' && p.kind === ExpansionPieceKind.Projectile) {
        const pw: number = 6 * scale;
        const ph: number = 20 * scale;
        this.fillRoundRect(ctx, (p.x - 3) * scale, (p.y - 10) * scale, pw, ph, pw / 2);
        ctx.fillStyle = this.sprites.getColor(host,
          p.owner === 0 ? $r('app.color.expansion_color_3') : $r('app.color.expansion_color_1'), '#F59E0B');
        ctx.fill();
        ctx.strokeStyle = '#FFFFFF';
        ctx.lineWidth = 1;
        ctx.stroke();
      } else if (this.gameId === 'grapple' && p.kind === ExpansionPieceKind.Anchor) {
        const cx: number = (p.x - cam) * scale;
        const cy: number = p.y * scale;
        const r: number = 15 * scale;
        ctx.beginPath();
        ctx.arc(cx, cy, r, 0, Math.PI * 2);
        ctx.strokeStyle = p.id === currentHook ? primaryColor : borderColor;
        ctx.lineWidth = p.id === currentHook ? 3 : 1;
        ctx.stroke();
        const anchorPm: image.PixelMap | null = this.sprites.getSprite(host, ExpansionArt.piece(this.gameId, p), 64, 64);
        if (anchorPm !== null) {
          const s: number = r * 1.32;
          ctx.drawImage(anchorPm, cx - s / 2, cy - s / 2, s, s);
        }
      } else {
        const artRes: Resource = this.gameId === 'airhockey' && p.kind === ExpansionPieceKind.Paddle && p.owner === 1
          ? $r('app.media.exp_air_opponent')
          : this.gameId === 'tanks' && p.kind === ExpansionPieceKind.Wall
            ? $r('app.media.exp_tanks_cover')
            : this.gameId === 'tanks' && p.kind === ExpansionPieceKind.Enemy
              ? $r('app.media.exp_tanks_enemy')
              : this.gameId === 'shooter' && p.kind === ExpansionPieceKind.Enemy
                ? $r('app.media.exp_shooter_foe')
                : ExpansionArt.piece(this.gameId, p);
        const pw: number = this.pieceWidth(p) * scale;
        const ph: number = this.pieceHeight(p) * scale;
        const px: number = this.pieceX(p) * scale;
        const py: number = this.pieceY(p) * scale;
        const pm: image.PixelMap | null = this.sprites.getSprite(host, artRes, 128, 128);
        if (pm !== null) {
          if (this.gameId === 'tanks' && (p.kind === ExpansionPieceKind.Actor || p.kind === ExpansionPieceKind.Enemy)) {
            ctx.save();
            ctx.translate(px + pw / 2, py + ph / 2);
            ctx.rotate(this.tankHeading(p) * Math.PI / 180);
            ctx.drawImage(pm, -pw / 2, -ph / 2, pw, ph);
            ctx.restore();
          } else {
            ctx.drawImage(pm, px, py, pw, ph);
          }
        }
      }
    }

    // Grapple rope
    if (this.gameId === 'grapple' && this.vm.state.selected >= 0 && pieces.length > 0) {
      const anchor: ExpansionPiece | undefined = pieces.find((p: ExpansionPiece) => p.id === this.vm.state.selected);
      if (anchor) {
        ctx.beginPath();
        ctx.moveTo((anchor.x - cam) * scale, anchor.y * scale);
        ctx.lineTo((pieces[0].x - cam) * scale, pieces[0].y * scale);
        ctx.strokeStyle = primaryColor;
        ctx.lineWidth = 3;
        ctx.stroke();
      }
    }

    // FruitSlice blade trail
    if (this.gameId === 'fruitslice' && this.bladePath.length > 1) {
      ctx.beginPath();
      for (let i: number = 0; i < this.bladePath.length; i++) {
        if (i === 0) { ctx.moveTo(this.bladePath[i][0], this.bladePath[i][1]); }
        else { ctx.lineTo(this.bladePath[i][0], this.bladePath[i][1]); }
      }
      ctx.strokeStyle = '#FFFFFF';
      ctx.lineWidth = 3;
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.stroke();
    }
  }

  touch(event: TouchEvent): void {
    if (this.gameId === 'fruitslice' && this.vm.state.phase !== 0) {
      if (event.type === TouchType.Down && event.touches.length > 0) {
        if (this.bladeTimer >= 0) { clearTimeout(this.bladeTimer); this.bladeTimer = -1; }
        this.bladePath = [[event.touches[0].x, event.touches[0].y]];
      } else if (event.type === TouchType.Move && this.vm.dragging && event.touches.length > 0) {
        this.bladePath = this.bladePath.slice(-5);
        this.bladePath = [...this.bladePath, [event.touches[0].x, event.touches[0].y]];
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        if (this.bladeTimer >= 0) { clearTimeout(this.bladeTimer); }
        this.bladeTimer = setTimeout(() => { this.bladePath = []; this.bladeTimer = -1; }, 150);
      }
    }
    if (this.gameId === 'flappy') {
      if (event.type === TouchType.Down && this.vm.state.phase !== 0) { this.vm.tap(0); }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.vm.setDragging(false); return; }
    if (event.touches.length === 0) { return; }
    if (event.type === TouchType.Down) { this.vm.setDragging(true); }
    if (this.gameId === 'shooter') {
      if (this.vm.state.pieces.length === 0) { return; }
      const x: number = event.touches[0].x / this.arenaScale(); const y: number = event.touches[0].y / this.arenaScale();
      if (event.type === TouchType.Down) {
        this.planeOffsetX = this.vm.state.pieces[0].x - x; this.planeOffsetY = this.vm.state.pieces[0].y - y;
      } else if (event.type === TouchType.Move && this.vm.dragging) {
        this.vm.aim(x + this.planeOffsetX, y + this.planeOffsetY);
      }
      return;
    }
    if (event.type === TouchType.Down || (event.type === TouchType.Move && this.vm.dragging && ['fruitslice', 'rollingball', 'shooter', 'tanks', 'survival', 'pingpong', 'airhockey'].includes(this.gameId))) {
      this.vm.aim(event.touches[0].x / this.arenaScale(), event.touches[0].y / this.arenaScale());
    }
  }
  hold(event: TouchEvent, command: number, release: number): void {
    if (event.type === TouchType.Down) { this.vm.setDragging(true); this.vm.tap(command); }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.vm.tap(release); this.vm.setDragging(false); }
  }
  build() {
    Column({ space: SpacingTokens.base }) {
      if (this.gameId === 'rollingball') {
        Text($r('app.string.rolling_touch_guide')).fontSize(FontTokens.sizeBodySmall).fontColor(SemanticColors.textSecondary)
        ToyRollingStage({ vm: this.vm })
      }
      else if (this.gameId === 'drift') { ToyDriftStage({ vm: this.vm, heightLimit: this.heightLimit }) }
      else { this.Arena() }
      if (this.vm.state.phase === 0 && this.gameId !== 'survival') {
        if (this.gameId === 'drift') {
          Button($r('app.string.expansion_ready')).width('100%').height($r('app.float.expansion_control_height'))
            .onClick(() => { this.vm.activate(); })
        } else {
          Button($r('app.string.expansion_ready')).onClick(() => { this.vm.activate(); })
        }
      }
      if (this.gameId === 'platformer') {
        Row({ space: SpacingTokens.sm }) {
          Button('←').layoutWeight(1).height($r('app.float.expansion_control_height')).id('platformer-left').accessibilityText($r('app.string.expansion_left'))
            .onTouch((event: TouchEvent) => { this.hold(event, 0, 3); })
          Button('→').layoutWeight(1).height($r('app.float.expansion_control_height')).id('platformer-right').accessibilityText($r('app.string.expansion_right'))
            .onTouch((event: TouchEvent) => { this.hold(event, 1, 3); })
          Blank().layoutWeight(0.35)
          Button($r('app.string.expansion_jump')).layoutWeight(1.6).height($r('app.float.expansion_control_height')).id('platformer-jump')
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.jumpFromTouch = true; this.vm.tap(2); }
              if (event.type === TouchType.Cancel) { this.jumpFromTouch = false; }
            }).onClick(() => { if (!this.jumpFromTouch) { this.vm.tap(2); } this.jumpFromTouch = false; })
        }.width('100%')
      }
      if (this.gameId === 'grapple') {
        Row({ space: SpacingTokens.sm }) {
          Button(this.vm.state.selected >= 0 ? $r('app.string.grapple_attached') : $r('app.string.expansion_hook'))
            .layoutWeight(1).height($r('app.float.expansion_control_height')).id('grapple-hook')
            .onTouch((event: TouchEvent) => {
              if (event.type === TouchType.Down) { this.hookPressedAt = Date.now(); this.vm.tap(0); }
              if (event.type === TouchType.Up && this.vm.state.selected >= 0 && Date.now() - this.hookPressedAt >= 300) { this.vm.tap(1); }
              if (event.type === TouchType.Cancel) { this.hookPressedAt = 0; }
            }).onClick(() => { if (this.hookPressedAt === 0) { this.vm.tap(0); } this.hookPressedAt = 0; })
          Button($r('app.string.expansion_release')).layoutWeight(1).height($r('app.float.expansion_control_height')).id('grapple-release')
            .enabled(this.vm.state.selected >= 0).onClick(() => { this.vm.tap(1); })
        }.width('100%')
      }
      if (this.gameId === 'flappy') { Button($r('app.string.expansion_flap')).id('flappy-flap').height($r('app.float.expansion_control_height')).width('100%').onClick(() => { this.vm.tap(0); }) }
      if (this.gameId === 'tanks') {
        Text($r('app.string.tanks_steer_hint')).fontSize(FontTokens.sizeBodySmall).fontColor(SemanticColors.textSecondary)
      }
      if (this.gameId === 'pingpong') {
        Text($r('app.string.pingpong_control_band')).width('100%').height($r('app.float.expansion_control_height'))
          .textAlign(TextAlign.Center).fontColor(SemanticColors.primary).backgroundColor(SemanticColors.selectionSurface)
          .borderRadius(RadiusTokens.md).id('pingpong-band').onTouch((event: TouchEvent) => {
            if (event.type === TouchType.Up || event.type === TouchType.Cancel) { this.vm.setDragging(false); return; }
            if (event.touches.length > 0) { this.vm.setDragging(true); this.vm.aim(event.touches[0].x / this.arenaScale(), 420); }
          })
      }
      if (this.gameId === 'survival' && this.vm.state.variant === 1) {
        Text($r('app.string.survival_points_cost', this.vm.state.data[1])).fontSize(FontTokens.sizeBodySmall)
          .fontColor(SemanticColors.textSecondary).id('survival-points')
        Row({ space: SpacingTokens.xs }) {
          Button($r('app.string.survival_power_tier', this.vm.state.board[0])).layoutWeight(1).height($r('app.float.home_action_min_height'))
            .padding(SpacingTokens.xs).id('survival-power').enabled(this.vm.state.data[1] >= 20 && this.vm.state.board[0] < 3).onClick(() => { this.vm.tap(0); })
          Button($r('app.string.survival_rate_tier', this.vm.state.board[1])).layoutWeight(1).height($r('app.float.home_action_min_height'))
            .padding(SpacingTokens.xs).id('survival-rate').enabled(this.vm.state.data[1] >= 20 && this.vm.state.board[1] < 3).onClick(() => { this.vm.tap(1); })
          Button($r('app.string.survival_restore_one')).layoutWeight(1).height($r('app.float.home_action_min_height')).padding(SpacingTokens.xs)
            .id('survival-heal').enabled(this.vm.state.data[1] >= 20 && this.vm.state.data[0] < 3).onClick(() => { this.vm.tap(2); })
        }.width('100%')
      }
      if (this.gameId === 'drift' && this.vm.state.phase !== 0) { Button($r('app.string.expansion_drift')).width('100%').height($r('app.float.expansion_control_height')).onClick(() => { this.vm.tap(0); }) }
      if (this.gameId === 'hillclimb' && this.vm.state.pieces.length > 0) {
        Text($r('app.string.hill_reading', Math.round(this.vm.state.pieces[0].vx), Math.round(-this.hillAngle(this.vm.state.pieces[0].x))))
          .id('hill-reading').fontSize(FontTokens.sizeBodySmall).fontColor(SemanticColors.textSecondary)
        Row({ space: SpacingTokens.sm }) {
          Button($r('app.string.expansion_brake')).layoutWeight(1).height($r('app.float.expansion_control_height')).id('hill-brake').onTouch((event: TouchEvent) => { this.hold(event, 1, 2); })
          Button($r('app.string.expansion_gas')).layoutWeight(1).height($r('app.float.expansion_control_height')).id('hill-gas').onTouch((event: TouchEvent) => { this.hold(event, 0, 2); })
        }.width('100%')
      }
    }.width('100%')
  }
  @Builder
  Arena() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.gameId !== 'shooter') { ExpansionBackdrop(this.gameId) }
      Canvas(this.canvasContext)
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
        .onReady(() => {
          this.canvasReady = true;
          this.drawFrame();
        })
      if (this.gameId === 'fruitslice' && this.vm.state.phase === 0) {
        Text($r('app.string.fruitslice_swipe_hint')).width('100%').textAlign(TextAlign.Center).fontColor(Color.White)
          .fontSize(FontTokens.sizeBody).translate({ y: 180 * this.arenaScale() }).hitTestBehavior(HitTestMode.None)
      }
      if (this.gameId === 'survival' && this.vm.state.phase === 0) {
        Row() { Button($r('app.string.expansion_ready')).id('survival-start').onClick(() => { this.vm.activate(); }) }
          .width('100%').justifyContent(FlexAlign.Center).translate({ y: 195 * this.arenaScale() })
      }
    }.id(WORLD_TOUCH_ARENAS.includes(this.gameId) ? this.gameId + '-arena' : '').width('100%')
      .constraintSize({ maxWidth: this.maxArenaWidth() }).aspectRatio(360 / 460).clip(true).backgroundColor(SemanticColors.boardBg).borderRadius(RadiusTokens.base)
      .onAreaChange((oldArea: Area, area: Area) => { this.measure(area); }).onTouch((event: TouchEvent) => { this.touch(event); })
  }
}
