import { image } from '@kit.ImageKit';
import { ExpansionViewModel } from '../viewmodel/ExpansionViewModel';
import { ExpansionPiece } from '../model/game/ExpansionState';
import { FRUIT_WARNING_Y } from '../model/game/ExpansionPhysics';
import { isDangerousFish } from '../model/game/ExpansionAdventure';
import { ExpansionArt } from '../common/ExpansionArt';
import { SemanticColors } from '../common/DesignTokens';
import { CanvasSpriteCache } from '../common/CanvasSpriteCache';

/**
 * Native 60fps Canvas layer for bubbleshooter, fruitmerge, fisheat, runner, and rhythm.
 * Replaces up to 120+ Image nodes with a single batched CanvasRenderingContext2D draw pass.
 */
@ComponentV2
export struct ExpansionArenaCanvas {
  @Param gameId: string = '';
  @Param vm: ExpansionViewModel = new ExpansionViewModel();
  @Param arenaWidth: number = 320;
  private canvasSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private canvasContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.canvasSettings);
  private canvasReady: boolean = false;
  private sprites: CanvasSpriteCache = new CanvasSpriteCache();

  private scaleFactor(): number { return this.arenaWidth / 360; }
  private arenaRadius(p: ExpansionPiece): number { return p.kind === 8 ? 70 : p.kind === 10 ? 50 : p.r; }

  aboutToDisappear(): void {
    this.sprites.releaseAll();
  }

  @Monitor('vm.state', 'arenaWidth', 'gameId')
  drawFrame(): void {
    if (!this.canvasReady) { return; }
    const ctx: CanvasRenderingContext2D = this.canvasContext;
    const scale: number = this.scaleFactor();
    const w: number = this.arenaWidth;
    const h: number = 460 * scale;
    const host = this.getUIContext().getHostContext();

    ctx.clearRect(0, 0, w, h);

    if (this.gameId === 'runner') {
      const laneW: number = w / 3;
      const laneHighlight: string = this.sprites.getColor(host, $r('app.color.runner_current_lane'), 'rgba(10,89,247,0.12)');
      ctx.fillStyle = laneHighlight;
      ctx.fillRect(this.vm.state.cursor * laneW, 0, laneW, h);
      ctx.strokeStyle = this.sprites.getColor(host, SemanticColors.textSecondary, '#666666');
      ctx.lineWidth = 2;
      for (let lane: number = 1; lane < 3; lane++) {
        ctx.beginPath();
        ctx.moveTo(lane * laneW, 0);
        ctx.lineTo(lane * laneW, h);
        ctx.stroke();
      }
    } else if (this.gameId === 'rhythm') {
      const laneW: number = w / 4;
      ctx.strokeStyle = this.sprites.getColor(host, SemanticColors.textSecondary, '#666666');
      ctx.lineWidth = 2;
      for (let lane: number = 1; lane < 4; lane++) {
        ctx.beginPath();
        ctx.moveTo(lane * laneW, 0);
        ctx.lineTo(lane * laneW, h);
        ctx.stroke();
      }
      ctx.fillStyle = this.sprites.getColor(host, SemanticColors.primary, '#0A59F7');
      ctx.fillRect(0, 398 * scale, w, 4);
    } else if (this.gameId === 'bubbleshooter') {
      const board: number[] = this.vm.state.board;
      const d: number = 38 * scale;
      for (let i: number = 0; i < board.length; i++) {
        const val: number = board[i];
        if (val <= 0) { continue; }
        const pm: image.PixelMap | null = this.sprites.getSprite(host, ExpansionArt.bubble(val - 1), 96, 96);
        const bx: number = (this.vm.bubbleX(i) - 19) * scale;
        const by: number = (this.vm.bubbleY(i) - 19) * scale;
        if (pm !== null) {
          ctx.drawImage(pm, bx, by, d, d);
        }
      }
      // Launcher circle + next bubble
      const lx: number = 180 * scale;
      const ly: number = 435 * scale;
      const lr: number = 23 * scale;
      ctx.beginPath();
      ctx.arc(lx, ly, lr, 0, Math.PI * 2);
      ctx.fillStyle = this.sprites.getColor(host, SemanticColors.surfaceHover, '#EEEEEE');
      ctx.fill();
      ctx.strokeStyle = this.sprites.getColor(host, SemanticColors.textSecondary, '#666666');
      ctx.lineWidth = 2;
      ctx.stroke();
      if (this.vm.state.pieces.length === 0) {
        const nextPm: image.PixelMap | null = this.sprites.getSprite(host, ExpansionArt.bubble(this.vm.state.next - 1), 96, 96);
        if (nextPm !== null) {
          const ns: number = lr * 1.72;
          ctx.drawImage(nextPm, lx - ns / 2, ly - ns / 2, ns, ns);
        }
      }
    } else if (this.gameId === 'fruitmerge') {
      ctx.fillStyle = this.sprites.getColor(host, SemanticColors.warning, '#ED6F21');
      ctx.fillRect(0, FRUIT_WARNING_Y * scale, w, Math.max(1, scale));
    }

    const pieces: ExpansionPiece[] = this.vm.state.pieces;
    const playerRadius: number = pieces.length > 0 ? pieces[0].r : 0;
    const goldColor: string = this.sprites.getColor(host, $r('app.color.toy_screw_gold'), '#EAB308');
    const errorColor: string = this.sprites.getColor(host, SemanticColors.errorText, '#E84026');

    for (let i: number = 0; i < pieces.length; i++) {
      const p: ExpansionPiece = pieces[i];
      if (!p.alive) { continue; }
      if (this.gameId === 'fisheat') {
        if (p.kind === 10) {
          ctx.beginPath();
          ctx.arc(p.x * scale, p.y * scale, (p.r + 4) * scale, 0, Math.PI * 2);
          ctx.strokeStyle = goldColor;
          ctx.lineWidth = 2;
          ctx.setLineDash([]);
          ctx.stroke();
        } else if (isDangerousFish(playerRadius, p.r)) {
          ctx.beginPath();
          ctx.arc(p.x * scale, p.y * scale, (p.r + 3) * scale, 0, Math.PI * 2);
          ctx.strokeStyle = errorColor;
          ctx.lineWidth = 2;
          ctx.setLineDash([4 * scale, 4 * scale]);
          ctx.stroke();
          ctx.setLineDash([]);
        }
      }
      const pm: image.PixelMap | null = this.sprites.getSprite(host, ExpansionArt.piece(this.gameId, p), 128, 128);
      const drawR: number = this.gameId === 'runner' ? p.r : this.arenaRadius(p);
      const ratio: number = drawR > 0 ? p.r / drawR : 1;
      const drawSize: number = drawR * 2 * scale * ratio;
      if (pm !== null) {
        if (this.gameId === 'fisheat' && p.vx < 0) {
          ctx.save();
          ctx.translate(p.x * scale, p.y * scale);
          ctx.scale(-1, 1);
          ctx.drawImage(pm, -drawSize / 2, -drawSize / 2, drawSize, drawSize);
          ctx.restore();
        } else {
          ctx.drawImage(pm, p.x * scale - drawSize / 2, p.y * scale - drawSize / 2, drawSize, drawSize);
        }
      }
    }
  }

  build() {
    Canvas(this.canvasContext)
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.None)
      .onReady(() => {
        this.canvasReady = true;
        this.drawFrame();
      })
  }
}
