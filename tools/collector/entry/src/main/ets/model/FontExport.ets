/*
 * 素笺手作 · 字形包 → TrueType 字体（纯 TS/ArkTS，无第三方依赖）
 *
 * 与 tools/compiler/build_font.py 保持同一套书写格参数和笔宽规则，但：
 * - 不改写输入记录；
 * - 不依赖 fontTools / shapely / PIL；
 * - 每笔直接输出同向闭合轮廓（带形 + 圆帽），TrueType 非零环绕规则会得到并集；
 * - 可选写入 SJHW 动态笔迹表，供素笺按笔顺播放。
 */

import { GlyphPoint, GlyphRecord, GlyphStroke } from './GlyphModel';

export const FONT_UPM: number = 1000;
export const FONT_DEFAULT_BASELINE: number = 0.88;
const CAP_SEGMENTS: number = 64;
const MAX_COORD: number = 32767;
const MIN_COORD: number = -32768;

/** 字体构建选项；默认值与本仓库发布的 Sujian Hand 字体一致。 */
export class FontBuildOptions {
  familyName: string = 'Sujian Hand';
  styleName: string = 'Regular';
  author: string = 'Xiwei753';
  weight: number = 1.5;
  baseline: number = FONT_DEFAULT_BASELINE;
  dynamic: boolean = true;
  version: string = 'Version 1.000';
  copyright: string = '';
  licenseText: string = '';
  licenseUrl: string = '';
}

class InkSample {
  x: number;
  y: number;
  radius: number;
  t: number;

  constructor(x: number, y: number, radius: number, t: number) {
    this.x = x;
    this.y = y;
    this.radius = radius;
    this.t = t;
  }
}

class StrokeShape {
  samples: InkSample[] = [];
  left: number[] = [];
  right: number[] = [];
  startCap: number[] = [];
  endCap: number[] = [];
  contours: number[][] = [];
  sourceStartNs: number = 0;
  sourceEndNs: number = 0;
}

class TimelineStroke {
  startMs: number = 0;
  endMs: number = 0;
  contours: number[][] = [];
  samples: number[][] = [];
  left: number[][] = [];
  right: number[][] = [];
  startCap: number[][] = [];
  endCap: number[][] = [];
}

class GlyphOut {
  code: number = -1;
  contours: number[][] = [];
  minX: number = 0;
  minY: number = 0;
  maxX: number = 0;
  maxY: number = 0;
  pointCount: number = 0;
  contourCount: number = 0;
  advanceWidth: number = FONT_UPM;
  lsb: number = 0;
  timeline: TimelineStroke[] = [];
  hasTimeline: boolean = false;
}

class TableData {
  tag: string;
  data: Uint8Array;

  constructor(tag: string, data: Uint8Array) {
    this.tag = tag;
    this.data = data;
  }
}

class PlacedTable {
  table: TableData;
  offset: number;

  constructor(table: TableData, offset: number) {
    this.table = table;
    this.offset = offset;
  }
}

class NameEntry {
  nameId: number;
  data: Uint8Array;

  constructor(nameId: number, data: Uint8Array) {
    this.nameId = nameId;
    this.data = data;
  }
}

class CodeSegment {
  start: number;
  end: number;
  gid: number;

  constructor(start: number, end: number, gid: number) {
    this.start = start;
    this.end = end;
    this.gid = gid;
  }
}

function finiteOr(value: number | undefined, fallback: number): number {
  return typeof value === 'number' && isFinite(value) ? value : fallback;
}

function roundInt(value: number): number {
  let n: number = Math.round(value);
  if (n > MAX_COORD) {
    n = MAX_COORD;
  }
  if (n < MIN_COORD) {
    n = MIN_COORD;
  }
  return n;
}

function round4(value: number): number {
  return Math.round(value * 10000) / 10000;
}

function pressureRadius(width: number, pressure: number): number {
  let p: number = pressure;
  if (p < 0) {
    p = 0;
  }
  if (p > 1) {
    p = 1;
  }
  return Math.max(width * (0.4 + 0.6 * p) / 2, 0.0);
}

function distance(ax: number, ay: number, bx: number, by: number): number {
  const dx: number = ax - bx;
  const dy: number = ay - by;
  return Math.sqrt(dx * dx + dy * dy);
}

/** 把一条浮点轮廓整理成 TrueType 顺时针整数轮廓；退化或重复点过多的轮廓返回 null。 */
function integerContour(raw: number[]): number[] | null {
  const pts: number[] = [];
  for (let i = 0; i + 1 < raw.length; i += 2) {
    const x: number = roundInt(raw[i]);
    const y: number = roundInt(raw[i + 1]);
    const n: number = pts.length;
    if (n < 2 || pts[n - 2] !== x || pts[n - 1] !== y) {
      pts.push(x);
      pts.push(y);
    }
  }
  if (pts.length >= 4 && pts[0] === pts[pts.length - 2] && pts[1] === pts[pts.length - 1]) {
    pts.length = pts.length - 2;
  }
  if (pts.length < 6) {
    return null;
  }
  let area: number = 0;
  const count: number = pts.length / 2;
  for (let i = 0; i < count; i++) {
    const j: number = (i + 1) % count;
    area += pts[i * 2] * pts[j * 2 + 1] - pts[j * 2] * pts[i * 2 + 1];
  }
  if (area === 0) {
    return null;
  }
  if (area > 0) {
    const reversed: number[] = [];
    for (let i = count - 1; i >= 0; i--) {
      reversed.push(pts[i * 2]);
      reversed.push(pts[i * 2 + 1]);
    }
    return reversed;
  }
  return pts;
}

function circleContour(cx: number, cy: number, radius: number): number[] {
  const pts: number[] = [];
  for (let i = 0; i < CAP_SEGMENTS; i++) {
    const angle: number = 2 * Math.PI * i / CAP_SEGMENTS;
    pts.push(cx + Math.cos(angle) * radius);
    pts.push(cy + Math.sin(angle) * radius);
  }
  return pts;
}

function buildStrokeShape(stroke: GlyphStroke, weight: number, baseline: number): StrokeShape | null {
  const rawWidth: number = finiteOr(stroke.width, 0);
  const width: number = rawWidth * weight;
  if (width <= 0.0006) {
    return null;
  }
  const sourcePoints: GlyphPoint[] = stroke.points === undefined || stroke.points === null
    ? [] : stroke.points.slice();
  if (sourcePoints.length === 0) {
    return null;
  }
  sourcePoints.sort((a: GlyphPoint, b: GlyphPoint): number => finiteOr(a.t, 0) - finiteOr(b.t, 0));

  const rawSamples: InkSample[] = [];
  for (let i = 0; i < sourcePoints.length; i++) {
    const p: GlyphPoint = sourcePoints[i];
    const x: number = finiteOr(p.x, NaN);
    const y: number = finiteOr(p.y, NaN);
    if (!isFinite(x) || !isFinite(y)) {
      continue;
    }
    const press: number = finiteOr(p.pressure, 1.0);
    const radius: number = Math.max(pressureRadius(width, press) * FONT_UPM, 0.35);
    rawSamples.push(new InkSample(x * FONT_UPM, (baseline - y) * FONT_UPM, radius, finiteOr(p.t, 0)));
  }
  if (rawSamples.length === 0) {
    return null;
  }

  let clean: InkSample[] = [];
  for (let i = 0; i < rawSamples.length; i++) {
    const item: InkSample = rawSamples[i];
    if (clean.length === 0 || distance(item.x, item.y, clean[clean.length - 1].x,
      clean[clean.length - 1].y) > 0.6) {
      clean.push(item);
    }
  }
  if (clean.length === 0) {
    return null;
  }

  if (clean.length >= 5) {
    const smoothed: InkSample[] = [];
    for (let i = 0; i < clean.length; i++) {
      const a: number = Math.max(0, i - 2);
      const b: number = Math.min(clean.length, i + 3);
      const count: number = b - a;
      let sx: number = 0;
      let sy: number = 0;
      let sr: number = 0;
      for (let j = a; j < b; j++) {
        sx += clean[j].x;
        sy += clean[j].y;
        sr += clean[j].radius;
      }
      smoothed.push(new InkSample(sx / count, sy / count, sr / count, clean[i].t));
    }
    clean = smoothed;
  }

  const shape: StrokeShape = new StrokeShape();
  shape.samples = clean;
  shape.sourceStartNs = clean[0].t;
  shape.sourceEndNs = rawSamples[rawSamples.length - 1].t;

  if (clean.length === 1) {
    const s: InkSample = clean[0];
    shape.left = [s.x, s.y];
    shape.right = [s.x, s.y];
    const cap: number[] | null = integerContour(circleContour(s.x, s.y, s.radius));
    if (cap === null) {
      return null;
    }
    shape.startCap = cap;
    shape.endCap = [];
    shape.contours = [cap];
    return shape;
  }

  const n: number = clean.length;
  const left: number[] = [];
  const right: number[] = [];
  for (let i = 0; i < n; i++) {
    const s: InkSample = clean[i];
    let dx: number = 0;
    let dy: number = 0;
    if (i === 0) {
      dx = clean[1].x - s.x;
      dy = clean[1].y - s.y;
    } else if (i === n - 1) {
      dx = s.x - clean[n - 2].x;
      dy = s.y - clean[n - 2].y;
    } else {
      dx = clean[i + 1].x - clean[i - 1].x;
      dy = clean[i + 1].y - clean[i - 1].y;
    }
    let ln: number = Math.sqrt(dx * dx + dy * dy);
    if (ln === 0) {
      ln = 1;
    }
    const nx: number = -dy / ln;
    const ny: number = dx / ln;
    left.push(s.x + nx * s.radius);
    left.push(s.y + ny * s.radius);
    right.push(s.x - nx * s.radius);
    right.push(s.y - ny * s.radius);
  }
  shape.left = left;
  shape.right = right;

  const band: number[] = left.slice();
  for (let i = n - 1; i >= 0; i--) {
    band.push(right[i * 2]);
    band.push(right[i * 2 + 1]);
  }
  const bandContour: number[] | null = integerContour(band);
  const startCap: number[] | null = integerContour(circleContour(clean[0].x, clean[0].y, clean[0].radius));
  const endCap: number[] | null = integerContour(
    circleContour(clean[n - 1].x, clean[n - 1].y, clean[n - 1].radius));
  shape.startCap = startCap === null ? [] : startCap;
  shape.endCap = endCap === null ? [] : endCap;
  if (bandContour !== null) {
    shape.contours.push(bandContour);
  }
  if (startCap !== null) {
    shape.contours.push(startCap);
  }
  if (endCap !== null) {
    shape.contours.push(endCap);
  }
  if (shape.contours.length === 0) {
    return null;
  }
  return shape;
}

function buildGlyph(record: GlyphRecord, weight: number, baseline: number): GlyphOut {
  const out: GlyphOut = new GlyphOut();
  const shapes: StrokeShape[] = [];
  for (let i = 0; i < record.strokes.length; i++) {
    const shape: StrokeShape | null = buildStrokeShape(record.strokes[i], weight, baseline);
    if (shape !== null) {
      shapes.push(shape);
    }
  }

  let hasPoints: boolean = false;
  for (let i = 0; i < shapes.length; i++) {
    const shape: StrokeShape = shapes[i];
    for (let c = 0; c < shape.contours.length; c++) {
      const contour: number[] = shape.contours[c];
      out.contours.push(contour);
      out.contourCount++;
      for (let k = 0; k + 1 < contour.length; k += 2) {
        const x: number = contour[k];
        const y: number = contour[k + 1];
        if (!hasPoints) {
          out.minX = x;
          out.maxX = x;
          out.minY = y;
          out.maxY = y;
          hasPoints = true;
        } else {
          if (x < out.minX) {
            out.minX = x;
          }
          if (x > out.maxX) {
            out.maxX = x;
          }
          if (y < out.minY) {
            out.minY = y;
          }
          if (y > out.maxY) {
            out.maxY = y;
          }
        }
        out.pointCount++;
      }
    }
  }
  out.lsb = hasPoints ? out.minX : 0;

  let previousSourceEnd: number | null = null;
  let previousEnd: number = 0;
  for (let i = 0; i < shapes.length; i++) {
    const shape: StrokeShape = shapes[i];
    if (shape.contours.length === 0 || shape.samples.length === 0) {
      continue;
    }
    const sourceStart: number = shape.samples[0].t;
    let startNs: number = previousEnd;
    if (previousSourceEnd !== null) {
      startNs += Math.max(0, sourceStart - previousSourceEnd);
    }
    const endNs: number = startNs + Math.max(0, shape.sourceEndNs - sourceStart);
    previousEnd = endNs;
    previousSourceEnd = shape.sourceEndNs;

    const ts: TimelineStroke = new TimelineStroke();
    ts.startMs = startNs / 1000000;
    ts.endMs = endNs / 1000000;
    ts.contours = shape.contours;
    for (let s = 0; s < shape.samples.length; s++) {
      const sample: InkSample = shape.samples[s];
      const ms: number = (startNs + Math.max(0, sample.t - sourceStart)) / 1000000;
      ts.samples.push([roundInt(sample.x), roundInt(sample.y), ms, round4(sample.radius)]);
    }
    for (let k = 0; k + 1 < shape.left.length; k += 2) {
      ts.left.push([roundInt(shape.left[k]), roundInt(shape.left[k + 1])]);
    }
    for (let k = 0; k + 1 < shape.right.length; k += 2) {
      ts.right.push([roundInt(shape.right[k]), roundInt(shape.right[k + 1])]);
    }
    if (shape.startCap.length > 0) {
      ts.startCap = [shape.startCap];
    }
    if (shape.endCap.length > 0) {
      ts.endCap = [shape.endCap];
    }
    out.timeline.push(ts);
    out.hasTimeline = true;
  }
  return out;
}

class ByteSink {
  private data: Uint8Array;
  private size: number = 0;

  constructor(capacity: number = 1024) {
    this.data = new Uint8Array(capacity > 0 ? capacity : 1024);
  }

  private ensure(extra: number): void {
    const need: number = this.size + extra;
    if (need <= this.data.length) {
      return;
    }
    let cap: number = this.data.length * 2;
    while (cap < need) {
      cap = cap * 2;
    }
    const next: Uint8Array = new Uint8Array(cap);
    next.set(this.data.subarray(0, this.size), 0);
    this.data = next;
  }

  u8(value: number): void {
    this.ensure(1);
    this.data[this.size] = value & 0xff;
    this.size++;
  }

  u16(value: number): void {
    this.ensure(2);
    const v: number = value & 0xffff;
    this.data[this.size] = (v >>> 8) & 0xff;
    this.data[this.size + 1] = v & 0xff;
    this.size += 2;
  }

  i16(value: number): void {
    this.u16(value & 0xffff);
  }

  u32(value: number): void {
    this.ensure(4);
    const v: number = value >>> 0;
    this.data[this.size] = (v >>> 24) & 0xff;
    this.data[this.size + 1] = (v >>> 16) & 0xff;
    this.data[this.size + 2] = (v >>> 8) & 0xff;
    this.data[this.size + 3] = v & 0xff;
    this.size += 4;
  }

  u64(value: number): void {
    const high: number = Math.floor(value / 4294967296);
    const low: number = value - high * 4294967296;
    this.u32(high);
    this.u32(low);
  }

  raw(bytes: Uint8Array): void {
    this.ensure(bytes.length);
    this.data.set(bytes, this.size);
    this.size += bytes.length;
  }

  ascii(text: string): void {
    this.ensure(text.length);
    for (let i = 0; i < text.length; i++) {
      this.data[this.size + i] = text.charCodeAt(i) & 0xff;
    }
    this.size += text.length;
  }

  pad4(): void {
    while (this.size % 4 !== 0) {
      this.u8(0);
    }
  }

  length(): number {
    return this.size;
  }

  bytes(): Uint8Array {
    return this.data.slice(0, this.size);
  }
}

function utf16be(text: string): Uint8Array {
  const out: Uint8Array = new Uint8Array(text.length * 2);
  for (let i = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    out[i * 2] = (code >>> 8) & 0xff;
    out[i * 2 + 1] = code & 0xff;
  }
  return out;
}

function asciiBytes(text: string): Uint8Array {
  const out: Uint8Array = new Uint8Array(text.length);
  for (let i = 0; i < text.length; i++) {
    out[i] = text.charCodeAt(i) & 0xff;
  }
  return out;
}

function tableChecksum(data: Uint8Array): number {
  let sum: number = 0;
  for (let i = 0; i < data.length; i += 4) {
    const b0: number = i < data.length ? data[i] : 0;
    const b1: number = i + 1 < data.length ? data[i + 1] : 0;
    const b2: number = i + 2 < data.length ? data[i + 2] : 0;
    const b3: number = i + 3 < data.length ? data[i + 3] : 0;
    const word: number = ((b0 << 24) | (b1 << 16) | (b2 << 8) | b3) >>> 0;
    sum = (sum + word) >>> 0;
  }
  return sum >>> 0;
}

function buildHead(glyphs: GlyphOut[], nowSeconds: number, fontRevision: number): Uint8Array {
  let minX: number = 0;
  let minY: number = 0;
  let maxX: number = 0;
  let maxY: number = 0;
  let has: boolean = false;
  for (let i = 0; i < glyphs.length; i++) {
    const g: GlyphOut = glyphs[i];
    if (g.pointCount === 0) {
      continue;
    }
    if (!has) {
      minX = g.minX;
      minY = g.minY;
      maxX = g.maxX;
      maxY = g.maxY;
      has = true;
    } else {
      if (g.minX < minX) {
        minX = g.minX;
      }
      if (g.minY < minY) {
        minY = g.minY;
      }
      if (g.maxX > maxX) {
        maxX = g.maxX;
      }
      if (g.maxY > maxY) {
        maxY = g.maxY;
      }
    }
  }
  const w: ByteSink = new ByteSink(64);
  w.u32(0x00010000);
  w.u32(fontRevision);
  w.u32(0);
  w.u32(0x5f0f3cf5);
  w.u16(3);
  w.u16(FONT_UPM);
  w.u64(nowSeconds);
  w.u64(nowSeconds);
  w.i16(minX);
  w.i16(minY);
  w.i16(maxX);
  w.i16(maxY);
  w.u16(0);
  w.u16(3);
  w.i16(2);
  w.i16(1);
  w.i16(0);
  return w.bytes();
}

function buildHhea(glyphs: GlyphOut[]): Uint8Array {
  let minLsb: number = 0;
  let minRsb: number = 0;
  let xMaxExtent: number = 0;
  let first: boolean = true;
  for (let i = 0; i < glyphs.length; i++) {
    const g: GlyphOut = glyphs[i];
    const lsb: number = g.lsb;
    let rsb: number = g.advanceWidth - lsb;
    if (g.pointCount > 0) {
      rsb = g.advanceWidth - lsb - (g.maxX - g.minX);
    }
    const extent: number = g.pointCount > 0 ? lsb + (g.maxX - g.minX) : lsb;
    if (first) {
      minLsb = lsb;
      minRsb = rsb;
      xMaxExtent = extent;
      first = false;
    } else {
      if (lsb < minLsb) {
        minLsb = lsb;
      }
      if (rsb < minRsb) {
        minRsb = rsb;
      }
      if (extent > xMaxExtent) {
        xMaxExtent = extent;
      }
    }
  }
  const w: ByteSink = new ByteSink(40);
  w.u32(0x00010000);
  w.i16(880);
  w.i16(-220);
  w.i16(0);
  w.u16(FONT_UPM);
  w.i16(minLsb);
  w.i16(minRsb);
  w.i16(xMaxExtent);
  w.i16(1);
  w.i16(0);
  w.i16(0);
  w.i16(0);
  w.i16(0);
  w.i16(0);
  w.i16(0);
  w.i16(0);
  w.u16(glyphs.length);
  return w.bytes();
}

function buildMaxp(glyphs: GlyphOut[]): Uint8Array {
  let maxPoints: number = 0;
  let maxContours: number = 0;
  for (let i = 0; i < glyphs.length; i++) {
    if (glyphs[i].pointCount > maxPoints) {
      maxPoints = glyphs[i].pointCount;
    }
    if (glyphs[i].contourCount > maxContours) {
      maxContours = glyphs[i].contourCount;
    }
  }
  const w: ByteSink = new ByteSink(40);
  w.u32(0x00010000);
  w.u16(glyphs.length);
  w.u16(maxPoints);
  w.u16(maxContours);
  w.u16(0);
  w.u16(0);
  w.u16(2);
  w.u16(0);
  w.u16(0);
  w.u16(0);
  w.u16(0);
  w.u16(0);
  w.u16(0);
  w.u16(0);
  w.u16(0);
  return w.bytes();
}

function buildOs2(glyphs: GlyphOut[]): Uint8Array {
  let firstChar: number = 0;
  let lastChar: number = 0;
  let firstSet: boolean = false;
  let range1: number = 0;
  let range2: number = 0;
  for (let i = 1; i < glyphs.length; i++) {
    const code: number = glyphs[i].code;
    if (code < 0) {
      continue;
    }
    const bmp: number = code > 0xffff ? 0xffff : code;
    if (!firstSet) {
      firstChar = bmp;
      lastChar = bmp;
      firstSet = true;
    } else {
      if (bmp < firstChar) {
        firstChar = bmp;
      }
      if (bmp > lastChar) {
        lastChar = bmp;
      }
    }
    if (code <= 0x007f) {
      range1 = (range1 | 0x00000001) >>> 0;
    } else if (code >= 0x0080 && code <= 0x00ff) {
      range1 = (range1 | 0x00000002) >>> 0;
    } else if (code >= 0x3400 && code <= 0x4dbf) {
      range2 = (range2 | 0x00010000) >>> 0;
    } else if (code >= 0x4e00 && code <= 0x9fff) {
      range2 = (range2 | 0x08000000) >>> 0;
    }
  }
  const w: ByteSink = new ByteSink(120);
  w.u16(3);
  w.i16(FONT_UPM);
  w.u16(400);
  w.u16(5);
  w.u16(0);
  for (let i = 0; i < 10; i++) {
    w.i16(0);
  }
  w.i16(0);
  for (let i = 0; i < 10; i++) {
    w.u8(0);
  }
  w.u32(range1);
  w.u32(range2);
  w.u32(0);
  w.u32(0);
  w.ascii('SUJI');
  w.u16(0);
  w.u16(firstChar);
  w.u16(lastChar);
  w.i16(820);
  w.i16(-180);
  w.i16(0);
  w.u16(900);
  w.u16(220);
  w.u32(0);
  w.u32(0);
  w.i16(0);
  w.i16(0);
  w.u16(0);
  w.u16(32);
  w.u16(0);
  return w.bytes();
}

function buildHmtx(glyphs: GlyphOut[]): Uint8Array {
  const w: ByteSink = new ByteSink(glyphs.length * 4);
  for (let i = 0; i < glyphs.length; i++) {
    w.u16(glyphs[i].advanceWidth);
    w.i16(glyphs[i].lsb);
  }
  return w.bytes();
}

function buildCmap(glyphs: GlyphOut[]): Uint8Array {
  const bmp: number[] = [];
  const allCodes: number[] = [];
  const allGids: number[] = [];
  let needFormat12: boolean = false;
  for (let i = 1; i < glyphs.length; i++) {
    const code: number = glyphs[i].code;
    if (code < 0) {
      continue;
    }
    allCodes.push(code);
    allGids.push(i);
    if (code <= 0xffff) {
      if (code !== 0xffff) {
        bmp.push(i);
      }
    } else {
      needFormat12 = true;
    }
  }
  bmp.sort((a: number, b: number): number => glyphs[a].code - glyphs[b].code);

  const segments: CodeSegment[] = [];
  for (let i = 0; i < bmp.length; i++) {
    const gid: number = bmp[i];
    const code: number = glyphs[gid].code;
    const last: CodeSegment | null = segments.length > 0 ? segments[segments.length - 1] : null;
    if (last !== null && code === last.end + 1 && gid === last.gid + (code - last.start)) {
      last.end = code;
    } else {
      segments.push(new CodeSegment(code, code, gid));
    }
  }
  const segCount: number = segments.length + 1;
  let searchRange: number = 2;
  let entrySelector: number = 0;
  while (searchRange * 2 <= segCount * 2) {
    searchRange *= 2;
    entrySelector++;
  }
  const rangeShift: number = segCount * 2 - searchRange;
  const format4Length: number = 16 + 8 * segCount;

  const f4: ByteSink = new ByteSink(format4Length);
  f4.u16(4);
  f4.u16(format4Length);
  f4.u16(0);
  f4.u16(segCount * 2);
  f4.u16(searchRange);
  f4.u16(entrySelector);
  f4.u16(rangeShift);
  for (let i = 0; i < segments.length; i++) {
    f4.u16(segments[i].end);
  }
  f4.u16(0xffff);
  f4.u16(0);
  for (let i = 0; i < segments.length; i++) {
    f4.u16(segments[i].start);
  }
  f4.u16(0xffff);
  for (let i = 0; i < segments.length; i++) {
    const seg: CodeSegment = segments[i];
    f4.i16((seg.gid - seg.start) & 0xffff);
  }
  f4.i16(1);
  for (let i = 0; i < segCount; i++) {
    f4.u16(0);
  }
  const format4: Uint8Array = f4.bytes();

  let format12: Uint8Array | null = null;
  if (needFormat12) {
    const groups: CodeSegment[] = [];
    for (let i = 0; i < allCodes.length; i++) {
      const code: number = allCodes[i];
      const gid: number = allGids[i];
      const last: CodeSegment | null = groups.length > 0 ? groups[groups.length - 1] : null;
      if (last !== null && code === last.end + 1 && gid === last.gid + (code - last.start)) {
        last.end = code;
      } else {
        groups.push(new CodeSegment(code, code, gid));
      }
    }
    const len: number = 16 + 12 * groups.length;
    const f12: ByteSink = new ByteSink(len);
    f12.u16(12);
    f12.u16(0);
    f12.u32(len);
    f12.u32(0);
    f12.u32(groups.length);
    for (let i = 0; i < groups.length; i++) {
      f12.u32(groups[i].start);
      f12.u32(groups[i].end);
      f12.u32(groups[i].gid);
    }
    format12 = f12.bytes();
  }

  const numTables: number = format12 === null ? 2 : 4;
  const headerSize: number = 4 + numTables * 8;
  const offset4: number = headerSize;
  const offset12: number = headerSize + format4.length;
  const w: ByteSink = new ByteSink(offset12 + (format12 === null ? 0 : format12.length));
  w.u16(0);
  w.u16(numTables);
  w.u16(0);
  w.u16(3);
  w.u32(offset4);
  if (format12 !== null) {
    w.u16(0);
    w.u16(4);
    w.u32(offset12);
  }
  w.u16(3);
  w.u16(1);
  w.u32(offset4);
  if (format12 !== null) {
    w.u16(3);
    w.u16(10);
    w.u32(offset12);
  }
  w.raw(format4);
  if (format12 !== null) {
    w.raw(format12);
  }
  return w.bytes();
}

function asciiNamePart(text: string): string {
  let out: string = '';
  for (let i = 0; i < text.length; i++) {
    const c: number = text.charCodeAt(i);
    const isDigit: boolean = c >= 48 && c <= 57;
    const isUpper: boolean = c >= 65 && c <= 90;
    const isLower: boolean = c >= 97 && c <= 122;
    if (isDigit || isUpper || isLower || c === 45) {
      out += text.charAt(i);
    }
  }
  return out;
}

/** PostScript 名只允许 ASCII；中文/空格家族名回退到稳定的 ASCII 名。 */
function postScriptName(family: string, style: string): string {
  let base: string = asciiNamePart(family);
  if (base.length === 0) {
    base = 'SujianHand';
  }
  let stylePart: string = asciiNamePart(style);
  if (stylePart.length === 0) {
    stylePart = 'Regular';
  }
  if (base.length > 48) {
    base = base.substring(0, 48);
  }
  if (stylePart.length > 12) {
    stylePart = stylePart.substring(0, 12);
  }
  return base + '-' + stylePart;
}

function buildName(options: FontBuildOptions): Uint8Array {
  const entries: NameEntry[] = [];
  let familyName: string = options.familyName.trim();
  if (familyName.length === 0) {
    familyName = 'Handwriting';
  }
  let styleName: string = options.styleName.trim();
  if (styleName.length === 0) {
    styleName = 'Regular';
  }
  const psName: string = postScriptName(familyName, styleName);
  const author: string = options.author.trim();
  let copyright: string = options.copyright.trim();
  if (copyright.length === 0 && author.length > 0) {
    copyright = 'Copyright ' + author;
  }
  if (copyright.length > 0) {
    entries.push(new NameEntry(0, utf16be(copyright)));
  }
  entries.push(new NameEntry(1, utf16be(familyName)));
  entries.push(new NameEntry(2, utf16be(styleName)));
  entries.push(new NameEntry(3, utf16be(familyName + ';1.0')));
  entries.push(new NameEntry(4, utf16be(familyName)));
  entries.push(new NameEntry(5, utf16be(options.version)));
  entries.push(new NameEntry(6, utf16be(psName)));
  if (options.licenseText.length > 0) {
    entries.push(new NameEntry(13, utf16be(options.licenseText)));
  }
  if (options.licenseUrl.length > 0) {
    entries.push(new NameEntry(14, utf16be(options.licenseUrl)));
  }
  let stringLength: number = 0;
  for (let i = 0; i < entries.length; i++) {
    stringLength += entries[i].data.length;
  }
  const stringOffset: number = 6 + entries.length * 12;
  const w: ByteSink = new ByteSink(stringOffset + stringLength);
  w.u16(0);
  w.u16(entries.length);
  w.u16(stringOffset);
  let offset: number = 0;
  for (let i = 0; i < entries.length; i++) {
    const entry: NameEntry = entries[i];
    w.u16(3);
    w.u16(1);
    w.u16(0x0409);
    w.u16(entry.nameId);
    w.u16(entry.data.length);
    w.u16(offset);
    offset += entry.data.length;
  }
  for (let i = 0; i < entries.length; i++) {
    w.raw(entries[i].data);
  }
  return w.bytes();
}

function buildPost(): Uint8Array {
  const w: ByteSink = new ByteSink(32);
  w.u32(0x00030000);
  w.u32(0);
  w.i16(0);
  w.i16(0);
  w.u32(0);
  w.u32(0);
  w.u32(0);
  w.u32(0);
  w.u32(0);
  return w.bytes();
}

function buildGlyf(glyphs: GlyphOut[]): Uint8Array {
  const sink: ByteSink = new ByteSink(4096);
  for (let i = 0; i < glyphs.length; i++) {
    const g: GlyphOut = glyphs[i];
    if (g.contours.length === 0) {
      continue;
    }
    if (g.contours.length > 32767) {
      throw new Error('字形轮廓过多');
    }
    sink.i16(g.contours.length);
    sink.i16(g.minX);
    sink.i16(g.minY);
    sink.i16(g.maxX);
    sink.i16(g.maxY);
    let pointIndex: number = 0;
    for (let c = 0; c < g.contours.length; c++) {
      pointIndex += g.contours[c].length / 2;
      sink.u16(pointIndex - 1);
    }
    sink.u16(0);
    for (let p = 0; p < g.pointCount; p++) {
      sink.u8(0x01);
    }
    let prevX: number = 0;
    for (let c = 0; c < g.contours.length; c++) {
      const contour: number[] = g.contours[c];
      for (let k = 0; k + 1 < contour.length; k += 2) {
        const dx: number = contour[k] - prevX;
        if (dx > 32767 || dx < -32768) {
          throw new Error('字形坐标溢出');
        }
        sink.i16(dx);
        prevX = contour[k];
      }
    }
    let prevY: number = 0;
    for (let c = 0; c < g.contours.length; c++) {
      const contour: number[] = g.contours[c];
      for (let k = 1; k < contour.length; k += 2) {
        const dy: number = contour[k] - prevY;
        if (dy > 32767 || dy < -32768) {
          throw new Error('字形坐标溢出');
        }
        sink.i16(dy);
        prevY = contour[k];
      }
    }
    if (sink.length() % 2 !== 0) {
      sink.u8(0);
    }
  }
  return sink.bytes();
}

function buildLoca(glyphs: GlyphOut[]): Uint8Array {
  const w: ByteSink = new ByteSink((glyphs.length + 1) * 4);
  let offset: number = 0;
  for (let i = 0; i < glyphs.length; i++) {
    w.u32(offset);
    const g: GlyphOut = glyphs[i];
    if (g.contours.length === 0) {
      continue;
    }
    const pointBytes: number = g.pointCount;
    const headerBytes: number = 10 + g.contourCount * 2 + 2;
    const xBytes: number = g.pointCount * 2;
    const yBytes: number = g.pointCount * 2;
    let len: number = headerBytes + pointBytes + xBytes + yBytes;
    if (len % 2 !== 0) {
      len++;
    }
    offset += len;
  }
  w.u32(offset);
  return w.bytes();
}

function jsonPointArray(points: number[][]): string {
  let out: string = '[';
  for (let i = 0; i < points.length; i++) {
    if (i > 0) {
      out += ',';
    }
    out += '[' + String(points[i][0]) + ',' + String(points[i][1]) + ']';
  }
  out += ']';
  return out;
}

function jsonContours(contours: number[][]): string {
  let out: string = '[';
  for (let i = 0; i < contours.length; i++) {
    if (i > 0) {
      out += ',';
    }
    const contour: number[] = contours[i];
    out += '[';
    for (let k = 0; k + 1 < contour.length; k += 2) {
      if (k > 0) {
        out += ',';
      }
      out += '[' + String(contour[k]) + ',' + String(contour[k + 1]) + ']';
    }
    out += ']';
  }
  out += ']';
  return out;
}

function jsonSamples(samples: number[][]): string {
  let out: string = '[';
  for (let i = 0; i < samples.length; i++) {
    if (i > 0) {
      out += ',';
    }
    out += '[' + String(samples[i][0]) + ',' + String(samples[i][1]) + ',' +
      String(samples[i][2]) + ',' + String(samples[i][3]) + ']';
  }
  out += ']';
  return out;
}

function buildTimelineJson(g: GlyphOut): string {
  let out: string = '{"durationMs":';
  const duration: number = g.timeline.length > 0 ? g.timeline[g.timeline.length - 1].endMs : 0;
  out += String(duration) + ',"strokes":[';
  for (let i = 0; i < g.timeline.length; i++) {
    if (i > 0) {
      out += ',';
    }
    const s: TimelineStroke = g.timeline[i];
    out += '{"startMs":' + String(s.startMs) + ',"endMs":' + String(s.endMs) +
      ',"contours":' + jsonContours(s.contours) +
      ',"samples":' + jsonSamples(s.samples) +
      ',"left":' + jsonPointArray(s.left) +
      ',"right":' + jsonPointArray(s.right) +
      ',"startCap":' + jsonContours(s.startCap) +
      ',"endCap":' + jsonContours(s.endCap) + '}';
  }
  out += ']}';
  return out;
}

function buildSjhw(glyphs: GlyphOut[]): Uint8Array {
  const payloads: Uint8Array[] = [];
  const codes: number[] = [];
  for (let i = 0; i < glyphs.length; i++) {
    const g: GlyphOut = glyphs[i];
    if (!g.hasTimeline || g.code < 0) {
      continue;
    }
    codes.push(g.code);
    payloads.push(asciiBytes(buildTimelineJson(g)));
  }
  const count: number = codes.length;
  const payloadBase: number = 8 + 12 * count;
  let payloadLength: number = 0;
  for (let i = 0; i < payloads.length; i++) {
    payloadLength += payloads[i].length;
  }
  const w: ByteSink = new ByteSink(payloadBase + payloadLength);
  w.u16(1);
  w.u16(0);
  w.u32(count);
  let offset: number = payloadBase;
  for (let i = 0; i < count; i++) {
    w.u32(codes[i]);
    w.u32(offset);
    w.u32(payloads[i].length);
    offset += payloads[i].length;
  }
  for (let i = 0; i < payloads.length; i++) {
    w.raw(payloads[i]);
  }
  return w.bytes();
}

/** 把采集器的字形记录构建成 TrueType 字体字节。 */
export function buildTtf(records: GlyphRecord[], options: FontBuildOptions): Uint8Array {
  const inputs: GlyphRecord[] = [];
  for (let i = 0; i < records.length; i++) {
    const rec: GlyphRecord = records[i];
    if (rec.ch === undefined || rec.ch === null || rec.ch.length === 0) {
      continue;
    }
    if (rec.strokes === undefined || rec.strokes === null) {
      rec.strokes = [];
    }
    inputs.push(rec);
  }
  inputs.sort((a: GlyphRecord, b: GlyphRecord): number => {
    const ca: number = a.ch.codePointAt(0) ?? -1;
    const cb: number = b.ch.codePointAt(0) ?? -1;
    return ca - cb;
  });
  const unique: GlyphRecord[] = [];
  let lastCode: number = -1;
  for (let i = 0; i < inputs.length; i++) {
    const code: number = inputs[i].ch.codePointAt(0) ?? -1;
    if (code < 0 || (code >= 0xd800 && code <= 0xdfff) || code === lastCode) {
      continue;
    }
    lastCode = code;
    unique.push(inputs[i]);
  }
  if (unique.length === 0) {
    throw new Error('没有找到可用的字形');
  }

  const weight: number = options.weight > 0 ? options.weight : 1.0;
  const baseline: number = isFinite(options.baseline) ? options.baseline : FONT_DEFAULT_BASELINE;
  const glyphs: GlyphOut[] = [];
  const notdef: GlyphOut = new GlyphOut();
  glyphs.push(notdef);
  for (let i = 0; i < unique.length; i++) {
    const g: GlyphOut = buildGlyph(unique[i], weight, baseline);
    g.code = unique[i].ch.codePointAt(0) ?? -1;
    glyphs.push(g);
  }

  const glyf: Uint8Array = buildGlyf(glyphs);
  const loca: Uint8Array = buildLoca(glyphs);
  const nowSeconds: number = Math.floor(Date.now() / 1000) + 2082844800;
  const tables: TableData[] = [
    new TableData('OS/2', buildOs2(glyphs)),
    new TableData('cmap', buildCmap(glyphs)),
    new TableData('glyf', glyf),
    new TableData('head', buildHead(glyphs, nowSeconds, 0x00010000)),
    new TableData('hhea', buildHhea(glyphs)),
    new TableData('hmtx', buildHmtx(glyphs)),
    new TableData('loca', loca),
    new TableData('maxp', buildMaxp(glyphs)),
    new TableData('name', buildName(options)),
    new TableData('post', buildPost())
  ];
  if (options.dynamic) {
    tables.push(new TableData('SJHW', buildSjhw(glyphs)));
  }
  tables.sort((a: TableData, b: TableData): number => {
    if (a.tag < b.tag) {
      return -1;
    }
    if (a.tag > b.tag) {
      return 1;
    }
    return 0;
  });

  const numTables: number = tables.length;
  let searchRange: number = 16;
  let entrySelector: number = 0;
  while (searchRange * 2 <= numTables * 16) {
    searchRange *= 2;
    entrySelector++;
  }
  const rangeShift: number = numTables * 16 - searchRange;
  const headerSize: number = 12 + numTables * 16;
  const placed: PlacedTable[] = [];
  let offset: number = headerSize;
  let totalLength: number = headerSize;
  for (let i = 0; i < tables.length; i++) {
    offset = Math.ceil(offset / 4) * 4;
    placed.push(new PlacedTable(tables[i], offset));
    const padded: number = Math.ceil(tables[i].data.length / 4) * 4;
    offset += padded;
    totalLength = offset;
  }

  const finalSink: ByteSink = new ByteSink(totalLength);
  finalSink.u32(0x00010000);
  finalSink.u16(numTables);
  finalSink.u16(searchRange);
  finalSink.u16(entrySelector);
  finalSink.u16(rangeShift);
  for (let i = 0; i < placed.length; i++) {
    const item: PlacedTable = placed[i];
    finalSink.ascii(item.table.tag);
    finalSink.u32(tableChecksum(item.table.data));
    finalSink.u32(item.offset);
    finalSink.u32(item.table.data.length);
  }
  for (let i = 0; i < placed.length; i++) {
    const item: PlacedTable = placed[i];
    while (finalSink.length() < item.offset) {
      finalSink.u8(0);
    }
    finalSink.raw(item.table.data);
  }
  while (finalSink.length() < totalLength) {
    finalSink.u8(0);
  }
  const result: Uint8Array = finalSink.bytes();
  const totalChecksum: number = tableChecksum(result);
  const adjustment: number = (0xb1b0afba - totalChecksum) >>> 0;
  let headOffset: number = -1;
  for (let i = 0; i < placed.length; i++) {
    if (placed[i].table.tag === 'head') {
      headOffset = placed[i].offset;
      break;
    }
  }
  if (headOffset >= 0) {
    result[headOffset + 8] = (adjustment >>> 24) & 0xff;
    result[headOffset + 9] = (adjustment >>> 16) & 0xff;
    result[headOffset + 10] = (adjustment >>> 8) & 0xff;
    result[headOffset + 11] = adjustment & 0xff;
  }
  return result;
}
