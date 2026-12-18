/*
 * 素笺手作 · 字形采集数据模型
 * 一个字形 = 若干笔；一个笔迹 = 若干采样点。
 * 坐标与笔宽都按书写格归一化到 0~1，方便本机或电脑端生成字体时等比缩放。
 */

/** 采样点：x/y 为格内归一化坐标，pressure 留作后续做笔锋。 */
export class GlyphPoint {
  x: number;
  y: number;
  pressure: number;
  // 手写笔参数：倾斜角（度）与采样时间（用于还原笔锋/速度）
  tiltX: number = 0;
  tiltY: number = 0;
  // 笔杆旋转角（度，系统支持时才有）
  roll: number = 0;
  // 采样速度（格宽/秒），由前后两点的时间与位移算出
  speed: number = 0;
  // 原始输入事件的开机单调时间，单位为纳秒。
  t: number = 0;

  constructor(x: number, y: number, pressure: number) {
    this.x = x;
    this.y = y;
    this.pressure = pressure;
  }
}

/** 一笔：width 为格宽的比例。 */
export class GlyphStroke {
  width: number;
  penType: string = 'stylus';
  points: GlyphPoint[];

  constructor(width: number) {
    this.width = width;
    this.points = [];
  }
}

/** 一个字的采集结果。 */
export class GlyphRecord {
  ch: string = '';
  strokes: GlyphStroke[] = [];
  updatedAt: number = 0;
}

/** 导出包的元信息。 */
export class GlyphExportMeta {
  app: string = 'sujian-handmade';
  version: number = 1;
  exportedAt: number = 0;
  count: number = 0;
  grid: string = 'square-2.0';
  pointTimeUnit: string = 'ns';
}

export function parseGlyph(text: string): GlyphRecord | null {
  try {
    const rec: GlyphRecord = JSON.parse(text) as GlyphRecord;
    if (rec === null || rec === undefined || rec.strokes === undefined || rec.strokes === null) {
      return null;
    }
    return rec;
  } catch (err) {
    return null;
  }
}
