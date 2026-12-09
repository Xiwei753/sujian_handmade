import { GlyphPoint, GlyphStroke } from './GlyphModel';

export class Recognition {
  kind: string;
  confidence: number;
  strokes: GlyphStroke[];

  constructor(kind: string, confidence: number, strokes: GlyphStroke[]) {
    this.kind = kind;
    this.confidence = Math.round(Math.max(0, Math.min(confidence, 1)) * 100) / 100;
    this.strokes = strokes;
  }
}

function distance(a: GlyphPoint, b: GlyphPoint): number {
  return Math.hypot(a.x - b.x, a.y - b.y);
}

function length(points: GlyphPoint[]): number {
  let total: number = 0;
  for (let i: number = 1; i < points.length; i++) {
    total += distance(points[i - 1], points[i]);
  }
  return total;
}

function fitStroke(base: GlyphStroke, vertices: number[][]): GlyphStroke {
  const stroke: GlyphStroke = new GlyphStroke(base.width);
  stroke.penType = base.penType;
  const count: number = base.points.length;
  for (let i: number = 0; i < vertices.length; i++) {
    const progress: number = i / Math.max(1, vertices.length - 1);
    const near: GlyphPoint = base.points[Math.round(progress * (count - 1))];
    const point: GlyphPoint = new GlyphPoint(vertices[i][0], vertices[i][1], near.pressure);
    point.tiltX = near.tiltX;
    point.tiltY = near.tiltY;
    point.roll = near.roll;
    point.speed = near.speed;
    point.t = base.points[0].t + progress * Math.max(0, base.points[count - 1].t - base.points[0].t);
    stroke.points.push(point);
  }
  return stroke;
}

class Bounds {
  x0: number = Infinity;
  x1: number = -Infinity;
  y0: number = Infinity;
  y1: number = -Infinity;
}

function bounds(points: GlyphPoint[]): Bounds {
  const b: Bounds = new Bounds();
  for (const p of points) {
    b.x0 = Math.min(b.x0, p.x);
    b.x1 = Math.max(b.x1, p.x);
    b.y0 = Math.min(b.y0, p.y);
    b.y1 = Math.max(b.y1, p.y);
  }
  return b;
}

function orderedCorners(points: GlyphPoint[], b: Bounds): number[][] {
  const corners: number[][] = [[b.x0, b.y0], [b.x1, b.y0], [b.x1, b.y1], [b.x0, b.y1]];
  const first: GlyphPoint = points[0];
  let start: number = 0;
  let shortest: number = Infinity;
  let direction: number = 0;
  for (let i: number = 0; i < corners.length; i++) {
    const d: number = Math.hypot(first.x - corners[i][0], first.y - corners[i][1]);
    if (d < shortest) {
      start = i;
      shortest = d;
    }
  }
  for (let i: number = 1; i < points.length; i++) {
    direction += points[i - 1].x * points[i].y - points[i].x * points[i - 1].y;
  }
  const step: number = direction >= 0 ? 1 : -1;
  const ordered: number[][] = [];
  for (let i: number = 0; i <= 4; i++) {
    ordered.push(corners[(start + i * step + 4) % 4]);
  }
  return ordered;
}

function detectArrow(strokes: GlyphStroke[]): Recognition | null {
  if (strokes.length < 2 || strokes.length > 3 || strokes.some((s: GlyphStroke): boolean => s.points.length < 2)) {
    return null;
  }
  const shaft: GlyphStroke = strokes[0];
  const a: GlyphPoint = shaft.points[0];
  const b: GlyphPoint = shaft.points[shaft.points.length - 1];
  const size: number = distance(a, b);
  if (size < 0.08 || size / length(shaft.points) < 0.90) {
    return null;
  }
  const head: GlyphPoint[] = strokes[1].points;
  let tip: GlyphPoint = head[0];
  let gap: number = distance(tip, b);
  for (const p of head) {
    const d: number = distance(p, b);
    if (d < gap) {
      tip = p;
      gap = d;
    }
  }
  if (gap > size * 0.20) {
    return null;
  }
  const ends: GlyphPoint[] = [];
  if (strokes.length === 2) {
    ends.push(head[0], head[head.length - 1]);
  } else {
    ends.push(distance(head[0], tip) > distance(head[head.length - 1], tip) ? head[0] : head[head.length - 1]);
    const last: GlyphPoint[] = strokes[2].points;
    if (Math.min(distance(last[0], b), distance(last[last.length - 1], b)) > size * 0.20) {
      return null;
    }
    ends.push(distance(last[0], b) > distance(last[last.length - 1], b) ? last[0] : last[last.length - 1]);
  }
  const ux: number = (b.x - a.x) / size;
  const uy: number = (b.y - a.y) / size;
  const projections: number[] = [];
  const sides: number[] = [];
  for (const end of ends) {
    projections.push((b.x - end.x) * ux + (b.y - end.y) * uy);
    sides.push((b.x - end.x) * uy - (b.y - end.y) * ux);
  }
  if (projections.some((p: number): boolean => p < size * 0.09 || p > size * 0.60) ||
    sides[0] / size * (sides[1] / size) > -0.005) {
    return null;
  }
  const cut: number = (projections[0] + projections[1]) / 2;
  const wing: number = (Math.abs(sides[0]) + Math.abs(sides[1])) / 2;
  const orient: number = sides[0] > 0 ? 1 : -1;
  const c: number[] = [b.x - cut * ux - wing * orient * uy, b.y - cut * uy + wing * orient * ux];
  const d: number[] = [b.x - cut * ux + wing * orient * uy, b.y - cut * uy - wing * orient * ux];
  const v: number[] = [b.x, b.y];
  const fitted: GlyphStroke[] = [fitStroke(shaft, [[a.x, a.y], v])];
  if (strokes.length === 2) {
    fitted.push(fitStroke(strokes[1], [c, v, d]));
  } else {
    fitted.push(fitStroke(strokes[1], distance(head[0], b) <= gap + Number.EPSILON ? [v, c] : [c, v]));
    const last: GlyphPoint[] = strokes[2].points;
    fitted.push(fitStroke(strokes[2], distance(last[0], b) < distance(last[last.length - 1], b) ? [v, d] : [d, v]));
  }
  return new Recognition('箭头', 0.9 - gap / size, fitted);
}

/** The candidate is an optional rendering fit; nothing mutates the original samples. */
export function recognize(strokes: GlyphStroke[]): Recognition | null {
  const arrow: Recognition | null = detectArrow(strokes);
  if (arrow !== null) {
    return arrow;
  }
  if (strokes.length !== 1 || strokes[0].points.length < 2) {
    return null;
  }
  const raw: GlyphStroke = strokes[0];
  const pts: GlyphPoint[] = raw.points;
  const first: GlyphPoint = pts[0];
  const last: GlyphPoint = pts[pts.length - 1];
  const pathLen: number = length(pts);
  const gap: number = distance(first, last);
  if (gap > 0.04 && gap / pathLen >= 0.94) {
    return new Recognition('线段', gap / pathLen, [fitStroke(raw, [[first.x, first.y], [last.x, last.y]])]);
  }
  const b: Bounds = bounds(pts);
  const rx: number = (b.x1 - b.x0) / 2;
  const ry: number = (b.y1 - b.y0) / 2;
  const extent: number = Math.hypot(rx, ry);
  if (pts.length < 4 || rx < 0.012 || ry < 0.012 ||
    gap > extent * 0.48 || pathLen < extent * 3) {
    return null;
  }
  const cx: number = b.x0 + rx;
  const cy: number = b.y0 + ry;
  let ellipseError: number = 0;
  let rectError: number = 0;
  let rectCorners: number = 0;
  for (const p of pts) {
    const u: number = Math.abs(p.x - cx) / rx;
    const v: number = Math.abs(p.y - cy) / ry;
    ellipseError += Math.abs(Math.hypot(u, v) - 1);
    rectError += Math.abs(Math.max(u, v) - 1);
    if (u > 0.70 && v > 0.70) {
      const slot: number = (p.x >= cx ? 1 : 0) + (p.y >= cy ? 2 : 0);
      rectCorners |= 1 << slot;
    }
  }
  ellipseError /= pts.length;
  rectError /= pts.length;
  if (rectCorners === 15 && rectError < 0.14 && rectError <= ellipseError * 0.8) {
    return new Recognition('矩形', 1 - rectError, [fitStroke(raw, orderedCorners(pts, b))]);
  }
  if (ellipseError < 0.17) {
    const vertices: number[][] = [];
    let twiceArea: number = 0;
    for (let i: number = 1; i < pts.length; i++) {
      twiceArea += (pts[i - 1].x - cx) * (pts[i].y - cy) - (pts[i].x - cx) * (pts[i - 1].y - cy);
    }
    const step: number = twiceArea >= 0 ? 1 : -1;
    const start: number = Math.atan2((first.y - cy) / ry, (first.x - cx) / rx);
    const circle: boolean = Math.min(rx, ry) >= Math.max(rx, ry) * 0.90;
    const radX: number = circle ? (rx + ry) / 2 : rx;
    const radY: number = circle ? radX : ry;
    for (let i: number = 0; i <= 48; i++) {
      const angle: number = start + step * i * Math.PI / 24;
      vertices.push([cx + radX * Math.cos(angle), cy + radY * Math.sin(angle)]);
    }
    return new Recognition(circle ? '圆' : '椭圆', 1 - ellipseError, [fitStroke(raw, vertices)]);
  }
  const until: number = last.t + Math.max(0, distance(first, last) / pathLen * (last.t - first.t));
  const closing: GlyphPoint = new GlyphPoint(first.x, first.y, first.pressure);
  closing.t = until;
  const outline: GlyphStroke = new GlyphStroke(raw.width);
  outline.penType = raw.penType;
  outline.points = raw.points.concat([closing]);
  return new Recognition('闭合轮廓', 1 - gap / extent, [outline]);
}
