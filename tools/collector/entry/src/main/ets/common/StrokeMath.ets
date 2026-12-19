/*
 * 素笺手作 · 笔迹命中与压力换算
 * 橡皮命中检测与笔/手指压感归一化，供书写页与自由手绘共用。
 */

import { GlyphPoint, GlyphStroke } from '../model/GlyphModel';

export class StrokeMath {
  static hitStroke(stroke: GlyphStroke, x: number, y: number, radius: number): boolean {
    const pts: GlyphPoint[] = stroke.points;
    const n: number = pts.length;
    if (n === 0) {
      return false;
    }
    if (n === 1) {
      return StrokeMath.distance(x, y, pts[0].x, pts[0].y) <= radius;
    }
    for (let i = 0; i < n - 1; i++) {
      if (StrokeMath.segmentDistance(x, y, pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y) <= radius) {
        return true;
      }
    }
    return false;
  }

  static pressureOf(touch: TouchObject, event: TouchEvent): number {
    if (touch.pressure !== undefined && touch.pressure > 0.001) {
      return StrokeMath.normalizePressure(touch.pressure);
    }
    if (event.pressure !== undefined && event.pressure > 0.001) {
      return StrokeMath.normalizePressure(event.pressure);
    }
    // 没有压力数据：笔按半压，手指按满压
    return event.sourceTool === SourceTool.Pen ? 0.5 : 1;
  }

  static normalizePressure(raw: number): number {
    let p: number = raw;
    if (p > 1.2) {
      p = p / 65535;
    }
    if (p < 0.01) {
      p = 0.01;
    }
    if (p > 1) {
      p = 1;
    }
    return p;
  }

  private static distance(x0: number, y0: number, x1: number, y1: number): number {
    const dx: number = x0 - x1;
    const dy: number = y0 - y1;
    return Math.sqrt(dx * dx + dy * dy);
  }

  private static segmentDistance(px: number, py: number, x0: number, y0: number, x1: number, y1: number): number {
    const dx: number = x1 - x0;
    const dy: number = y1 - y0;
    const len2: number = dx * dx + dy * dy;
    if (len2 <= 0.0000001) {
      return StrokeMath.distance(px, py, x0, y0);
    }
    let t: number = ((px - x0) * dx + (py - y0) * dy) / len2;
    if (t < 0) {
      t = 0;
    }
    if (t > 1) {
      t = 1;
    }
    return StrokeMath.distance(px, py, x0 + t * dx, y0 + t * dy);
  }
}
