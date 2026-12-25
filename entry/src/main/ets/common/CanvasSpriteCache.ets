import { image } from '@kit.ImageKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/**
 * API 24-safe PixelMap & color cache for CanvasRenderingContext2D.
 * Avoids API 26-only ImageBitmap(Resource) and invalidates entries on theme change.
 */
export class CanvasSpriteCache {
  private sprites: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private colors: Map<number, string> = new Map<number, string>();
  private lastColorMode: number = -999;

  syncTheme(context: common.Context | undefined): void {
    if (!context) { return; }
    const uiCtx: common.UIAbilityContext = context as common.UIAbilityContext;
    const mode: number = uiCtx.config?.colorMode ?? -1;
    if (this.lastColorMode !== -999 && mode !== this.lastColorMode) {
      this.releaseAll();
    }
    this.lastColorMode = mode;
  }

  getSprite(
    context: common.Context | undefined,
    res: Resource,
    bucketWidth: number = 128,
    bucketHeight: number = bucketWidth
  ): image.PixelMap | null {
    if (!context) { return null; }
    this.syncTheme(context);
    const w: number = Math.max(16, Math.round(bucketWidth));
    const h: number = Math.max(16, Math.round(bucketHeight));
    const key: string = res.id.toString() + ':' + w.toString() + 'x' + h.toString();
    const cached: image.PixelMap | undefined = this.sprites.get(key);
    if (cached !== undefined) { return cached; }
    try {
      const bytes: Uint8Array = context.resourceManager.getMediaContentSync(res.id);
      const buf: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
      const src: image.ImageSource = image.createImageSource(buf);
      try {
        const pm: image.PixelMap = src.createPixelMapSync({ desiredSize: { width: w, height: h } });
        this.sprites.set(key, pm);
        return pm;
      } finally {
        src.release();
      }
    } catch (e) {
      hilog.warn(0x0000, 'LittleGames', 'Canvas sprite load failed for id %{public}d', res.id);
      return null;
    }
  }

  getColor(context: common.Context | undefined, res: Resource, fallback: string = '#888888'): string {
    if (!context) { return fallback; }
    this.syncTheme(context);
    const cached: string | undefined = this.colors.get(res.id);
    if (cached !== undefined) { return cached; }
    try {
      const argb: number = context.resourceManager.getColorSync(res.id);
      const a: number = ((argb >>> 24) & 0xFF) / 255;
      const r: number = (argb >>> 16) & 0xFF;
      const g: number = (argb >>> 8) & 0xFF;
      const b: number = argb & 0xFF;
      const css: string = 'rgba(' + r.toString() + ',' + g.toString() + ',' + b.toString() + ',' + a.toFixed(3) + ')';
      this.colors.set(res.id, css);
      return css;
    } catch (e) {
      return fallback;
    }
  }

  releaseAll(): void {
    this.sprites.forEach((pm: image.PixelMap) => {
      try { pm.release(); } catch (e) { /* already released */ }
    });
    this.sprites.clear();
    this.colors.clear();
  }
}
