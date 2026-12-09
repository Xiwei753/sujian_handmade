import { GlyphPoint, GlyphStroke } from './GlyphModel';

export const ART_MAX_BYTES: number = 8 * 1024 * 1024;
const MAX_POINTS: number = 100000;
const MAX_TIME_MS: number = 120000;
const FORMAT: string = 'sujian.handdrawn';

export class ArtSource {
  canvasRatio: number = 0.7;
  strokes: GlyphStroke[] = [];
  refinedStrokes?: GlyphStroke[];
}

export class ArtCanvas {
  width: number = 0;
  height: number = 0;
}

export class ArtColor {
  role: string = 'foreground';
  rgba?: number[];
}

export class ArtStroke {
  points: number[][] = [];
}

export class ArtResource {
  id: string = 'icon.search';
  kind: string = 'icon';
  canvas: ArtCanvas = new ArtCanvas();
  color: ArtColor = new ArtColor();
  animated: boolean = true;
  strokes: ArtStroke[] = [];
  source?: ArtSource;
}

export class ArtPack {
  format: string = FORMAT;
  version: number = 1;
  name: string = '我的手绘资源';
  author?: string;
  license?: string;
  resources: ArtResource[] = [];
}

export class ArtDraft {
  name: string = '我的手绘资源';
  id: string = 'icon.search';
  kind: string = 'icon';
  color: ArtColor = new ArtColor();
  animated: boolean = true;
  source: ArtSource = new ArtSource();
  author?: string;
  license?: string;
}

function validId(id: string): boolean {
  return typeof id === 'string' && id.length <= 128 && /^[a-z][a-z0-9]*(\.[a-z][a-z0-9]*)+$/.test(id);
}

function validKind(kind: string): boolean {
  return kind === 'icon' || kind === 'decoration' || kind === 'animation' || kind === 'component';
}

function validColor(color: ArtColor): boolean {
  if (!color || (color.role !== 'foreground' && color.role !== 'accent' && color.role !== 'fixed')) {
    return false;
  }
  if (color.role !== 'fixed') {
    return color.rgba === undefined;
  }
  const rgba: number[] | undefined = color.rgba;
  return rgba !== undefined && Array.isArray(rgba) && rgba.length === 4 &&
    rgba.every((value: number): boolean => Number.isInteger(value) && value >= 0 && value <= 255);
}

function validSource(source: ArtSource): boolean {
  if (!source || !Number.isFinite(source.canvasRatio) ||
    source.canvasRatio < 0.1 || source.canvasRatio > 8 || !Array.isArray(source.strokes)) {
    return false;
  }
  return validInk(source.strokes) && (source.refinedStrokes === undefined || validInk(source.refinedStrokes));
}

function validInk(strokes: GlyphStroke[]): boolean {
  if (!Array.isArray(strokes)) {
    return false;
  }
  let count: number = 0;
  for (const stroke of strokes) {
    if (!stroke || !Number.isFinite(stroke.width) || stroke.width <= 0 || stroke.width > 1 ||
      !Array.isArray(stroke.points) || stroke.points.length === 0) {
      return false;
    }
    count += stroke.points.length;
    if (count > MAX_POINTS) {
      return false;
    }
    for (const point of stroke.points) {
      if (!point || !Number.isFinite(point.x) || !Number.isFinite(point.y) ||
        !Number.isFinite(point.t) || !Number.isFinite(point.pressure)) {
        return false;
      }
    }
  }
  return true;
}

export function readDraft(text: string): ArtDraft {
  const draft: ArtDraft = JSON.parse(text) as ArtDraft;
  if (!draft || !validSource(draft.source) || !validKind(draft.kind) || !validColor(draft.color) ||
    typeof draft.id !== 'string' || typeof draft.name !== 'string' || typeof draft.animated !== 'boolean') {
    throw new Error('手绘草稿损坏');
  }
  return draft;
}

function rounded(n: number): number {
  return Math.round(n * 1000000) / 1000000;
}

/** Original stylus data stays in source; timeline uses canvas-space radii in milliseconds. */
export function compileDraft(draft: ArtDraft): ArtResource {
  if (!validId(draft.id)) {
    throw new Error('资源 ID 应写成 icon.search 这样的格式');
  }
  if (!validKind(draft.kind) || !validColor(draft.color) || !validSource(draft.source)) {
    throw new Error('手绘资源数据无效或太大');
  }
  const result: ArtResource = new ArtResource();
  result.id = draft.id;
  result.kind = draft.kind;
  result.color = draft.color;
  result.animated = draft.animated;
  result.source = draft.source;
  let minX: number = Infinity;
  let minY: number = Infinity;
  let maxX: number = -Infinity;
  let maxY: number = -Infinity;
  let priorSourceEnd: number | undefined = undefined;
  let priorEnd: number = 0;
  for (const ink of (draft.source.refinedStrokes ?? draft.source.strokes)) {
    const ordered: GlyphPoint[] = ink.points.slice().sort((a: GlyphPoint, b: GlyphPoint): number => a.t - b.t);
    const sourceStart: number = ordered[0].t;
    const start: number = priorEnd + (priorSourceEnd === undefined ? 0 : Math.max(0, sourceStart - priorSourceEnd));
    const stroke: ArtStroke = new ArtStroke();
    for (const p of ordered) {
      const t: number = draft.animated ? (start + p.t - sourceStart) / 1000000 : 0;
      if (t > MAX_TIME_MS) {
        throw new Error('笔迹时间轴超过两分钟，可以关闭动态导出');
      }
      const r: number = ink.width * (0.4 + 0.6 * Math.max(0, Math.min(p.pressure, 1))) / 2;
      stroke.points.push([p.x, p.y, t, r]);
      minX = Math.min(minX, p.x - r);
      maxX = Math.max(maxX, p.x + r);
      minY = Math.min(minY, p.y - r);
      maxY = Math.max(maxY, p.y + r);
    }
    result.strokes.push(stroke);
    priorSourceEnd = ordered[ordered.length - 1].t;
    priorEnd = start + priorSourceEnd - sourceStart;
  }
  if (result.strokes.length === 0) {
    throw new Error('请先画一笔');
  }
  const side: number = Math.max(maxX - minX, maxY - minY);
  const padding: number = side * 0.06;
  const scale: number = 960 / (side + 2 * padding);
  if (!Number.isFinite(scale)) {
    throw new Error('笔迹尺寸无效');
  }
  result.canvas.width = rounded((maxX - minX + 2 * padding) * scale);
  result.canvas.height = rounded((maxY - minY + 2 * padding) * scale);
  for (const stroke of result.strokes) {
    for (const point of stroke.points) {
      point[0] = rounded((point[0] - minX + padding) * scale);
      point[1] = rounded((point[1] - minY + padding) * scale);
      point[2] = rounded(point[2]);
      point[3] = rounded(point[3] * scale);
      if (point[3] <= 0) {
        throw new Error('笔迹半径太小');
      }
    }
  }
  return result;
}

export function packDraft(draft: ArtDraft): ArtPack {
  const pack: ArtPack = new ArtPack();
  pack.name = draft.name.trim();
  if (!pack.name) {
    throw new Error('请填写资源包名称');
  }
  pack.author = draft.author;
  pack.license = draft.license;
  pack.resources = [compileDraft(draft)];
  return pack;
}

export function parsePack(text: string): ArtPack {
  const pack: ArtPack = JSON.parse(text) as ArtPack;
  if (!pack || pack.format !== FORMAT || pack.version !== 1 || typeof pack.name !== 'string' ||
    !pack.name.trim() || !Array.isArray(pack.resources) || pack.resources.length < 1 || pack.resources.length > 128 ||
    (pack.author !== undefined && typeof pack.author !== 'string') ||
    (pack.license !== undefined && typeof pack.license !== 'string')) {
    throw new Error('资源包不完整或版本不支持');
  }
  let count: number = 0;
  const ids: Set<string> = new Set<string>();
  for (const r of pack.resources) {
    if (!r || !validId(r.id) || ids.has(r.id) || !validKind(r.kind) || !validColor(r.color) ||
      typeof r.animated !== 'boolean' || !r.canvas ||
      !Number.isFinite(r.canvas.width) || r.canvas.width <= 0 || r.canvas.width > 8192 ||
      !Number.isFinite(r.canvas.height) || r.canvas.height <= 0 || r.canvas.height > 8192 ||
      !Array.isArray(r.strokes) || !r.strokes.length) {
      throw new Error('资源编号、画布或笔迹数据无效');
    }
    ids.add(r.id);
    let lastT: number = 0;
    for (const stroke of r.strokes) {
      if (!stroke || !Array.isArray(stroke.points) || !stroke.points.length) {
        throw new Error('资源包含空笔画');
      }
      count += stroke.points.length;
      if (count > MAX_POINTS) {
        throw new Error('采样点太多');
      }
      for (const p of stroke.points) {
        if (!Array.isArray(p) || p.length !== 4 || !p.every((n: number): boolean => Number.isFinite(n)) ||
          p[2] < lastT || p[2] > MAX_TIME_MS || p[3] <= 0 ||
          p[0] < p[3] || p[1] < p[3] || p[0] + p[3] > r.canvas.width || p[1] + p[3] > r.canvas.height) {
          throw new Error('采样点超出画布或时间轴乱序');
        }
        lastT = p[2];
      }
    }
  }
  return pack;
}

export function editResource(pack: ArtPack, index: number): ArtDraft {
  const resource: ArtResource = pack.resources[index];
  const draft: ArtDraft = new ArtDraft();
  draft.name = pack.name;
  draft.id = resource.id;
  draft.kind = resource.kind;
  draft.color = resource.color;
  draft.animated = resource.animated;
  draft.author = pack.author;
  draft.license = pack.license;
  const source: ArtSource | undefined = resource.source;
  if (source !== undefined && validSource(source)) {
    draft.source = source;
    return draft;
  }
  // Third-party packs may omit raw stylus data; reconstruct an editable approximation.
  const size: number = Math.max(resource.canvas.width, resource.canvas.height);
  draft.source.canvasRatio = resource.canvas.height / resource.canvas.width;
  if (draft.source.canvasRatio > 8 || draft.source.canvasRatio < 0.1) {
    draft.source.canvasRatio = 1;
  }
  for (const stroke of resource.strokes) {
    let width: number = 0;
    for (const p of stroke.points) {
      width = Math.max(width, 2 * p[3] / size);
    }
    const ink: GlyphStroke = new GlyphStroke(width);
    for (const p of stroke.points) {
      const press: number = Math.max(0, Math.min((2 * p[3] / (size * width) - 0.4) / 0.6, 1));
      const x: number = (p[0] + (size - resource.canvas.width) / 2) / size;
      const y: number = (p[1] + (size * draft.source.canvasRatio - resource.canvas.height) / 2) / size;
      const sample: GlyphPoint = new GlyphPoint(x, y, press);
      sample.t = Math.round(p[2] * 1000000);
      ink.points.push(sample);
    }
    draft.source.strokes.push(ink);
  }
  return draft;
}

export function artDuration(resource: ArtResource): number {
  if (!resource.animated) {
    return 0;
  }
  const points: number[][] = resource.strokes[resource.strokes.length - 1].points;
  return points[points.length - 1][2];
}

export function artFrame(stroke: ArtStroke, elapsed: number): number[][] {
  let lo: number = 0;
  let hi: number = stroke.points.length;
  while (lo < hi) {
    const mid: number = Math.floor((lo + hi) / 2);
    if (stroke.points[mid][2] <= elapsed) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  if (lo <= 0) {
    return [];
  }
  if (lo >= stroke.points.length) {
    return stroke.points;
  }
  const a: number[] = stroke.points[lo - 1];
  const b: number[] = stroke.points[lo];
  const ratio: number = (elapsed - a[2]) / (b[2] - a[2]);
  const frame: number[][] = stroke.points.slice(0, lo);
  if (ratio > 0) {
    frame.push([a[0] + (b[0] - a[0]) * ratio, a[1] + (b[1] - a[1]) * ratio,
      elapsed, a[3] + (b[3] - a[3]) * ratio]);
  }
  return frame;
}
