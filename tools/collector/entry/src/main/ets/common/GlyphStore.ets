/*
 * 素笺手作 · 字形本地存储
 * 每个字一个 JSON（filesDir/glyphs/uXXXX.json）；可在本机直接生成 .ttf，
 * 也保留原始 zip 作为私有备份。本类不改写原始采集记录。
 */

import { fileIo as fs } from '@kit.CoreFileKit';
import { zlib } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { GlyphExportMeta, GlyphRecord, parseGlyph } from '../model/GlyphModel';

const DOMAIN: number = 0x0002;
const TAG: string = 'SujianGlyphStore';

export class GlyphStore {
  private readonly glyphDir: string;
  private readonly cacheDir: string;

  constructor(filesDir: string, cacheDir: string) {
    this.glyphDir = filesDir + '/glyphs';
    this.cacheDir = cacheDir;
    this.ensureDir();
  }

  private ensureDir(): void {
    try {
      if (!fs.accessSync(this.glyphDir)) {
        fs.mkdirSync(this.glyphDir, true);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'mkdir failed: %{public}s', JSON.stringify(err));
    }
  }

  private pathOf(ch: string): string {
    const code: number | undefined = ch.codePointAt(0);
    const value: number = code === undefined ? 0 : code;
    return this.glyphDir + '/u' + value.toString(16).padStart(4, '0') + '.json';
  }

  has(ch: string): boolean {
    try {
      return fs.accessSync(this.pathOf(ch));
    } catch (err) {
      return false;
    }
  }

  load(ch: string): GlyphRecord | null {
    try {
      const path: string = this.pathOf(ch);
      if (!fs.accessSync(path)) {
        return null;
      }
      const text: string = fs.readTextSync(path);
      const rec: GlyphRecord | null = parseGlyph(text);
      if (rec === null) {
        return null;
      }
      rec.ch = ch;
      return rec;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'load failed: %{public}s', JSON.stringify(err));
      return null;
    }
  }

  /** 读取全部已写字形，供本机直接生成字体。 */
  loadAll(): GlyphRecord[] {
    const records: GlyphRecord[] = [];
    try {
      const files: string[] = fs.listFileSync(this.glyphDir);
      for (let i = 0; i < files.length; i++) {
        const f: string = files[i];
        if (!f.startsWith('u') || !f.endsWith('.json')) {
          continue;
        }
        const hex: string = f.substring(1, f.length - 5);
        const code: number = parseInt(hex, 16);
        if (Number.isNaN(code) || code < 0 || code > 0x10ffff ||
          (code >= 0xd800 && code <= 0xdfff)) {
          continue;
        }
        try {
          const text: string = fs.readTextSync(this.glyphDir + '/' + f);
          const rec: GlyphRecord | null = parseGlyph(text);
          if (rec === null) {
            continue;
          }
          rec.ch = String.fromCodePoint(code);
          records.push(rec);
        } catch (err) {
          hilog.warn(DOMAIN, TAG, 'skip bad glyph: %{public}s', f);
        }
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'list failed: %{public}s', JSON.stringify(err));
    }
    return records;
  }

  /** 把生成的 TrueType 字节写入缓存目录，返回可供保存对话框复制的路径。 */
  writeTtf(bytes: Uint8Array): string {
    const path: string = this.cacheDir + '/sujian-hand-' + Date.now().toString() + '.ttf';
    const file = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    try {
      if (fs.writeSync(file.fd, bytes.buffer as ArrayBuffer) !== bytes.byteLength) {
        throw new Error('字体写入不完整');
      }
    } finally {
      fs.closeSync(file);
    }
    return path;
  }

  /** 空笔迹视为删除该字。 */
  save(record: GlyphRecord): boolean {
    try {
      if (record.strokes.length === 0) {
        this.remove(record.ch);
        return true;
      }
      record.updatedAt = Date.now();
      const file = fs.openSync(this.pathOf(record.ch),
        fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
      fs.writeSync(file.fd, JSON.stringify(record));
      fs.closeSync(file);
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'save failed: %{public}s', JSON.stringify(err));
      return false;
    }
  }

  remove(ch: string): void {
    try {
      const path: string = this.pathOf(ch);
      if (fs.accessSync(path)) {
        fs.unlinkSync(path);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'remove failed: %{public}s', JSON.stringify(err));
    }
  }

  count(chars: string[]): number {
    let written: number = 0;
    for (let i = 0; i < chars.length; i++) {
      if (this.has(chars[i])) {
        written++;
      }
    }
    return written;
  }

  /** 已写字形的码点集合（一次目录扫描，避免逐字 accessSync）。 */
  writtenCodes(): Set<number> {
    const codes: Set<number> = new Set<number>();
    try {
      const files: string[] = fs.listFileSync(this.glyphDir);
      for (let i = 0; i < files.length; i++) {
        const f: string = files[i];
        if (f.startsWith('u') && f.endsWith('.json')) {
          const hex: string = f.substring(1, f.length - 5);
          const code: number = parseInt(hex, 16);
          if (!Number.isNaN(code)) {
            codes.add(code);
          }
        }
      }
    } catch (err) {
      // 目录还不存在时返回空集合
    }
    return codes;
  }

  writtenCount(): number {
    try {
      const files: string[] = fs.listFileSync(this.glyphDir);
      let n: number = 0;
      for (let i = 0; i < files.length; i++) {
        if (files[i].endsWith('.json')) {
          n++;
        }
      }
      return n;
    } catch (err) {
      return 0;
    }
  }

  /** 打包所有已写字形为原始笔迹备份，返回 zip 的沙箱路径。 */
  async exportZip(): Promise<string> {
    const stamp: number = Date.now();
    const stage: string = this.cacheDir + '/glyph_export_' + stamp.toString();
    fs.mkdirSync(stage, true);
    let count: number = 0;
    try {
      const files: string[] = fs.listFileSync(this.glyphDir);
      for (let i = 0; i < files.length; i++) {
        const name: string = files[i];
        if (!name.endsWith('.json')) {
          continue;
        }
        fs.copyFileSync(this.glyphDir + '/' + name, stage + '/' + name);
        count++;
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'collect failed: %{public}s', JSON.stringify(err));
    }

    const meta: GlyphExportMeta = new GlyphExportMeta();
    meta.exportedAt = stamp;
    meta.count = count;
    const metaFile = fs.openSync(stage + '/meta.json',
      fs.OpenMode.READ_WRITE | fs.OpenMode.CREATE | fs.OpenMode.TRUNC);
    fs.writeSync(metaFile.fd, JSON.stringify(meta));
    fs.closeSync(metaFile);

    const zipPath: string = this.cacheDir + '/sujian-glyphs-' + stamp.toString() + '.zip';
    await zlib.compressFile(stage, zipPath, {
      level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION
    });
    return zipPath;
  }
}
