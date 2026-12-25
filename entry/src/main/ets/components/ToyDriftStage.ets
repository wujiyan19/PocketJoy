import { ExpansionViewModel } from '../viewmodel/ExpansionViewModel';
import { DriftLevels } from '../model/game/ToyLevelRules';
import { FontTokens, RadiusTokens, SemanticColors, SpacingTokens } from '../common/DesignTokens';
import { GameBoardArt } from './GameBoardArt';
import { CanvasSpriteCache } from '../common/CanvasSpriteCache';
import { image } from '@kit.ImageKit';

@ComponentV2
export struct ToyDriftStage {
  @Param vm: ExpansionViewModel = new ExpansionViewModel();
  @Param heightLimit: number = 460;
  @Local availableWidth: number = 320;
  @Local widthVp: number = 320;
  private canvasSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private canvasContext: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.canvasSettings);
  private canvasReady: boolean = false;
  private sprites: CanvasSpriteCache = new CanvasSpriteCache();

  viewScale(): number { return this.widthVp / 360; }
  center(y: number): number { return DriftLevels.center(this.vm.state, this.vm.state.time + (390 - y) / 100); }
  @Computed get nextBendY(): number {
    for (let y: number = 310; y >= 34; y -= 12) {
      if (Math.abs(this.center(y - 28) - this.center(y + 28)) >= 4) { return y; }
    }
    return -1;
  }
  @Computed get bendSide(): number {
    return this.nextBendY >= 0 && this.center(this.nextBendY - 28) > this.center(this.nextBendY + 28) ? 1 : -1;
  }
  edge(side: number, extra: number = 0): number[][] {
    const points: number[][] = [];
    for (let i: number = 0; i <= 50; i++) {
      const y: number = i * 9.2;
      points.push([(this.center(y) + side * (DriftLevels.halfWidth(this.vm.state) + extra)) * this.viewScale(), y * this.viewScale()]);
    }
    return points;
  }
  road(extra: number): number[][] { return this.edge(-1, extra).concat(this.edge(1, extra).reverse()); }
  carX(): number { return this.vm.state.pieces[0]?.x ?? 180; }

  aboutToDisappear(): void {
    this.sprites.releaseAll();
  }

  @Monitor('vm.state', 'widthVp')
  drawFrame(): void {
    if (!this.canvasReady) { return; }
    const ctx: CanvasRenderingContext2D = this.canvasContext;
    const scale: number = this.viewScale();
    const w: number = this.widthVp;
    const h: number = 460 * scale;
    const host = this.getUIContext().getHostContext();

    ctx.clearRect(0, 0, w, h);

    // Shoulder polygon
    const shoulderPts: number[][] = this.road(7);
    ctx.beginPath();
    for (let i: number = 0; i < shoulderPts.length; i++) {
      if (i === 0) { ctx.moveTo(shoulderPts[i][0], shoulderPts[i][1]); }
      else { ctx.lineTo(shoulderPts[i][0], shoulderPts[i][1]); }
    }
    ctx.closePath();
    ctx.fillStyle = this.sprites.getColor(host, $r('app.color.toy_drift_shoulder'), '#9C8D79');
    ctx.fill();

    // Road polygon
    const roadPts: number[][] = this.road(0);
    ctx.beginPath();
    for (let i: number = 0; i < roadPts.length; i++) {
      if (i === 0) { ctx.moveTo(roadPts[i][0], roadPts[i][1]); }
      else { ctx.lineTo(roadPts[i][0], roadPts[i][1]); }
    }
    ctx.closePath();
    ctx.fillStyle = this.sprites.getColor(host, $r('app.color.toy_drift_road'), '#464D57');
    ctx.fill();

    // Left & right road edges
    const edgeColor: string = this.sprites.getColor(host, $r('app.color.toy_drift_edge'), '#FFFFFF');
    ctx.strokeStyle = edgeColor;
    ctx.lineWidth = Math.max(1, 2 * scale);
    ctx.setLineDash([]);
    for (const side of [-1, 1]) {
      const pts: number[][] = this.edge(side);
      ctx.beginPath();
      for (let i: number = 0; i < pts.length; i++) {
        if (i === 0) { ctx.moveTo(pts[i][0], pts[i][1]); }
        else { ctx.lineTo(pts[i][0], pts[i][1]); }
      }
      ctx.stroke();
    }

    // Animated dashed centerline
    const centerPts: number[][] = this.edge(0);
    ctx.beginPath();
    for (let i: number = 0; i < centerPts.length; i++) {
      if (i === 0) { ctx.moveTo(centerPts[i][0], centerPts[i][1]); }
      else { ctx.lineTo(centerPts[i][0], centerPts[i][1]); }
    }
    ctx.strokeStyle = this.sprites.getColor(host, $r('app.color.toy_drift_marking'), '#FFD666');
    ctx.lineWidth = Math.max(1, 2 * scale);
    ctx.setLineDash([8 * scale, 14 * scale]);
    ctx.lineDashOffset = -this.vm.state.time * 100 * scale;
    ctx.stroke();
    ctx.setLineDash([]);

    // Upcoming bend sign
    const bendY: number = this.nextBendY;
    if (bendY >= 0) {
      const signX: number = (this.center(bendY) + this.bendSide * (DriftLevels.halfWidth(this.vm.state) - 19) - 14) * scale;
      const signY: number = (bendY - 12) * scale;
      const sw: number = 28 * scale;
      const sh: number = 24 * scale;
      const sr: number = 6 * scale;
      ctx.beginPath();
      ctx.moveTo(signX + sr, signY);
      ctx.arcTo(signX + sw, signY, signX + sw, signY + sh, sr);
      ctx.arcTo(signX + sw, signY + sh, signX, signY + sh, sr);
      ctx.arcTo(signX, signY + sh, signX, signY, sr);
      ctx.arcTo(signX, signY, signX + sw, signY, sr);
      ctx.closePath();
      ctx.fillStyle = this.sprites.getColor(host, $r('app.color.toy_drift_sign_face'), '#FFF3C4');
      ctx.fill();
      ctx.strokeStyle = this.sprites.getColor(host, $r('app.color.toy_drift_sign_ink'), '#3D2B1F');
      ctx.lineWidth = 1;
      ctx.stroke();
      ctx.fillStyle = this.sprites.getColor(host, $r('app.color.toy_drift_sign_ink'), '#3D2B1F');
      ctx.font = 'bold ' + Math.round(16 * scale).toString() + 'vp sans-serif';
      ctx.textAlign = 'center';
      ctx.textBaseline = 'middle';
      ctx.fillText(this.bendSide > 0 ? '→' : '←', signX + sw / 2, signY + sh / 2);
    }

    // Drift car sprite
    const carCenterX: number = this.carX() * scale;
    const carCenterY: number = (365 + 25) * scale;
    const carW: number = 30 * scale;
    const carH: number = 50 * scale;
    const vx: number = this.vm.state.pieces[0]?.vx ?? 1;
    const angleRad: number = (vx > 0 ? 12 : -12) * Math.PI / 180;
    const pm: image.PixelMap | null = this.sprites.getSprite(host, $r('app.media.toy_drift_car'), 96, 160);
    ctx.save();
    ctx.translate(carCenterX, carCenterY);
    ctx.rotate(angleRad);
    if (pm !== null) {
      ctx.drawImage(pm, -carW / 2, -carH / 2, carW, carH);
    } else {
      ctx.fillStyle = '#E5484D';
      ctx.fillRect(-carW / 2, -carH / 2, carW, carH);
    }
    ctx.restore();

    // Direction indicator above car
    ctx.fillStyle = '#FFFFFF';
    ctx.font = 'bold ' + Math.round(15 * scale).toString() + 'vp sans-serif';
    ctx.textAlign = 'center';
    ctx.textBaseline = 'middle';
    ctx.fillText(vx > 0 ? '→' : '←', carCenterX, 352 * scale);
  }

  build() {
    Column({ space: SpacingTokens.sm }) {
      Text($r('app.string.toy_drift_hint')).fontSize(FontTokens.sizeCaption).fontColor(SemanticColors.textSecondary)
      Stack({ alignContent: Alignment.TopStart }) {
        GameBoardArt($r('app.media.exp_board_drift'))
        Canvas(this.canvasContext)
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.None)
          .onReady(() => {
            this.canvasReady = true;
            this.drawFrame();
          })
      }.width(Math.min(this.availableWidth, this.heightLimit * 360 / 460)).aspectRatio(360 / 460)
        .backgroundColor($r('app.color.toy_drift_grass')).borderRadius(RadiusTokens.lg).clip(true).id('toy-drift-board')
        .onTouch((event: TouchEvent) => { if (event.type === TouchType.Down && this.vm.state.phase !== 0) { this.vm.tap(0); } })
        .onAreaChange((oldArea: Area, area: Area) => {
          const width: number = Number(area.width);
          if (Number.isFinite(width) && width > 0) { this.widthVp = width; }
        })
    }.width('100%').onAreaChange((oldArea: Area, area: Area) => {
      const width: number = Number(area.width);
      if (Number.isFinite(width) && width > 0) { this.availableWidth = width; }
    })
  }
}
