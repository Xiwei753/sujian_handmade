/*
 * 素笺手作 · Canvas 2D 绘制
 * 把书写格、笔迹、手绘资源的 Canvas 2D 绘制逻辑集中到可复用类中。
 */
import { GlyphPoint, GlyphStroke } from '../model/GlyphModel';
import { ArtResource, artFrame } from '../model/HanddrawnPack';

export class CanvasTheme {
  // 颜色由页面从 $r('app.color.*') 解析后写入，Canvas 接口只接受颜色字符串。
  ink: string = '';
  gridLine: string = '';
  gridBase: string = '';
  artAccent: string = '';
}

export class CanvasPainter {
  private ctx: CanvasRenderingContext2D;
  private theme: CanvasTheme = new CanvasTheme();

  constructor(ctx: CanvasRenderingContext2D) {
    this.ctx = ctx;
  }

  setTheme(theme: CanvasTheme): void {
    this.theme = theme;
  }

  /** 笔宽随压力变化：最轻约 40%，压满 100%。 */
  strokeWidth(stroke: GlyphStroke, pressure: number): number {
    let p: number = pressure;
    if (p < 0) {
      p = 0;
    }
    if (p > 1) {
      p = 1;
    }
    return stroke.width * (0.4 + 0.6 * p);
  }

  drawLine(x0: number, y0: number, x1: number, y1: number, width: number, gridSize: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const s: number = gridSize;
    ctx.beginPath();
    ctx.strokeStyle = this.theme.ink;
    ctx.lineWidth = Math.max(width * s, 0.8);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.moveTo(x0 * s, y0 * s);
    ctx.lineTo(x1 * s, y1 * s);
    ctx.stroke();
  }

  drawQuad(x0: number, y0: number, cx: number, cy: number, x1: number, y1: number, width: number,
    gridSize: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const s: number = gridSize;
    ctx.beginPath();
    ctx.strokeStyle = this.theme.ink;
    ctx.lineWidth = Math.max(width * s, 0.8);
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.moveTo(x0 * s, y0 * s);
    ctx.quadraticCurveTo(cx * s, cy * s, x1 * s, y1 * s);
    ctx.stroke();
  }

  drawDot(x: number, y: number, radius: number, gridSize: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const s: number = gridSize;
    ctx.beginPath();
    ctx.fillStyle = this.theme.ink;
    ctx.arc(x * s, y * s, Math.max(radius * s, 0.8), 0, Math.PI * 2);
    ctx.fill();
  }

  /** 对应原 redraw 的书写页分支：清屏 + 画网格 + 画全部笔迹。 */
  redrawGlyph(strokes: GlyphStroke[], gridSize: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    const size: number = gridSize;
    if (size <= 0) {
      return;
    }
    ctx.clearRect(0, 0, ctx.width, ctx.height);
    this.drawGrid(size);
    for (let i = 0; i < strokes.length; i++) {
      this.drawWholeStroke(strokes[i], size);
    }
  }

  private drawGrid(size: number): void {
    const ctx: CanvasRenderingContext2D = this.ctx;
    ctx.beginPath();
    ctx.strokeStyle = this.theme.gridLine;
    ctx.lineWidth = 1;
    ctx.moveTo(size / 2, 0);
    ctx.lineTo(size / 2, size);
    ctx.moveTo(0, size / 2);
    ctx.lineTo(size, size / 2);
    ctx.stroke();

    // 基线 0.88、x 高度线 0.38、大写高线 0.18（格子 = 1 em）
    ctx.beginPath();
    ctx.strokeStyle = this.theme.gridBase;
    ctx.setLineDash([6, 6]);
    ctx.moveTo(0, size * 0.88);
    ctx.lineTo(size, size * 0.88);
    ctx.moveTo(0, size * 0.38);
    ctx.lineTo(size, size * 0.38);
    ctx.moveTo(0, size * 0.18);
    ctx.lineTo(size, size * 0.18);
    ctx.stroke();
    ctx.setLineDash([]);
  }

  private drawWholeStroke(stroke: GlyphStroke, gridSize: number): void {
    const pts: GlyphPoint[] = stroke.points;
    const n: number = pts.length;
    if (n === 0) {
      return;
    }
    if (n === 1) {
      this.drawDot(pts[0].x, pts[0].y, this.strokeWidth(stroke, pts[0].pressure) / 2, gridSize);
      return;
    }
    let lastMidX: number = (pts[0].x + pts[1].x) / 2;
    let lastMidY: number = (pts[0].y + pts[1].y) / 2;
    const w01: number = (this.strokeWidth(stroke, pts[0].pressure) + this.strokeWidth(stroke, pts[1].pressure)) / 2;
    this.drawLine(pts[0].x, pts[0].y, lastMidX, lastMidY, w01, gridSize);
    for (let i = 1; i < n - 1; i++) {
      const mx: number = (pts[i].x + pts[i + 1].x) / 2;
      const my: number = (pts[i].y + pts[i + 1].y) / 2;
      this.drawQuad(lastMidX, lastMidY, pts[i].x, pts[i].y, mx, my,
        this.strokeWidth(stroke, pts[i].pressure), gridSize);
      lastMidX = mx;
      lastMidY = my;
    }
    this.drawLine(lastMidX, lastMidY, pts[n - 1].x, pts[n - 1].y,
      this.strokeWidth(stroke, pts[n - 1].pressure), gridSize);
  }

  drawArtInk(strokes: GlyphStroke[], from: number, gridSize: number): void {
    this.ctx.beginPath();
    this.ctx.fillStyle = this.theme.ink;
    for (const stroke of strokes) {
      for (let i: number = from; i < stroke.points.length; i++) {
        const p: GlyphPoint = stroke.points[i];
        const prev: GlyphPoint = i > 0 ? stroke.points[i - 1] : p;
        this.appendArtOutline(p.x * gridSize, p.y * gridSize, this.strokeWidth(stroke, p.pressure) / 2,
          prev.x * gridSize, prev.y * gridSize, i > 0 ? this.strokeWidth(stroke, prev.pressure) / 2 : 0);
      }
    }
    this.ctx.fill();
  }

  drawArtPreview(resource: ArtResource, gridSize: number, artRatio: number, elapsed: number): void {
    const scale: number = 0.84 * Math.min(gridSize / resource.canvas.width,
      gridSize * artRatio / resource.canvas.height);
    const dx: number = (gridSize - resource.canvas.width * scale) / 2;
    const dy: number = (gridSize * artRatio - resource.canvas.height * scale) / 2;
    this.ctx.clearRect(0, 0, this.ctx.width, this.ctx.height);
    this.ctx.beginPath();
    const c: number[] | undefined = resource.color.rgba;
    this.ctx.fillStyle = resource.color.role === 'fixed' && c !== undefined ?
      'rgba(' + c[0] + ',' + c[1] + ',' + c[2] + ',' + c[3] / 255 + ')' :
      (resource.color.role === 'accent' ? this.theme.artAccent : this.theme.ink);
    for (const stroke of resource.strokes) {
      const points: number[][] = artFrame(stroke, elapsed);
      for (let i: number = 0; i < points.length; i++) {
        const p: number[] = points[i];
        const prev: number[] = i > 0 ? points[i - 1] : p;
        this.appendArtOutline(dx + p[0] * scale, dy + p[1] * scale, p[3] * scale,
          dx + prev[0] * scale, dy + prev[1] * scale, i > 0 ? prev[3] * scale : 0);
      }
    }
    this.ctx.fill();
  }

  /** All nonzero filled subpaths share one winding so overlap has no extra opacity. */
  private appendArtOutline(x: number, y: number, r: number, priorX: number, priorY: number, priorR: number): void {
    this.ctx.moveTo(x + r, y);
    this.ctx.arc(x, y, r, 0, 2 * Math.PI, false);
    this.ctx.closePath();
    const n: number = Math.hypot(x - priorX, y - priorY);
    if (n <= 0 || priorR <= 0) {
      return;
    }
    const dx: number = (priorY - y) / n;
    const dy: number = (x - priorX) / n;
    this.ctx.moveTo(priorX - priorR * dx, priorY - priorR * dy);
    this.ctx.lineTo(x - r * dx, y - r * dy);
    this.ctx.lineTo(x + r * dx, y + r * dy);
    this.ctx.lineTo(priorX + priorR * dx, priorY + priorR * dy);
    this.ctx.closePath();
  }
}
