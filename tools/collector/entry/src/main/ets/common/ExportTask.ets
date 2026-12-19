/*
 * 素笺手作 · 日志 / 字体 / 笔迹包导出任务
 * 纯执行逻辑，不持有页面状态；提示文案与日志与 Index 保持逐字一致。
 */

import { fileIo as fs } from '@kit.CoreFileKit';
import { picker } from '@kit.CoreFileKit';
import { GlyphStore } from './GlyphStore';
import { Log } from './Logger';
import { GlyphRecord } from '../model/GlyphModel';
import { buildTtf, FontBuildOptions } from '../model/FontExport';

export class ExportTask {
  static async exportLogs(cacheDir: string, host: Context | undefined): Promise<string | null> {
    const name: string = 'sujian-log-' + Date.now().toString() + '.txt';
    const src: string = Log.copyTo(cacheDir, name);
    if (src.length === 0) {
      return '日志还没有生成';
    }
    if (host === undefined) {
      return null;
    }
    try {
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(host);
      const uris: string[] = await docPicker.save({ newFileNames: [name] });
      if (uris.length === 0) {
        return '已取消';
      }
      ExportTask.copyToUri(src, uris[0]);
      Log.i('log', 'exported ' + name);
      return '日志已导出：' + name;
    } catch (err) {
      Log.e('log', 'export failed ' + JSON.stringify(err));
      return '日志导出失败';
    }
  }

  static async exportFont(store: GlyphStore, fontFamily: string, fontAuthor: string,
    fontLicense: string, fontWeight: number, fontDynamic: boolean,
    host: Context | undefined): Promise<string> {
    try {
      const records: GlyphRecord[] = store.loadAll();
      if (records.length === 0) {
        return '还没有写过字';
      }
      const options: FontBuildOptions = new FontBuildOptions();
      const family: string = fontFamily.trim();
      options.familyName = family.length > 0 ? family : '我的手写体';
      options.author = fontAuthor.trim();
      options.copyright = options.author.length > 0 ? 'Copyright ' + options.author : '';
      options.licenseText = fontLicense.trim();
      options.weight = fontWeight / 100;
      options.dynamic = fontDynamic;
      const bytes: Uint8Array = buildTtf(records, options);
      const ttfPath: string = store.writeTtf(bytes);
      const name: string = 'sujian-hand-' + Date.now().toString() + '.ttf';
      if (host === undefined) {
        return '已生成：' + ttfPath;
      }
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(host);
      const uris: string[] = await docPicker.save({ newFileNames: [name] });
      if (uris.length === 0) {
        Log.i('font', 'cancelled');
        return '已取消（字体仍在应用缓存内）';
      }
      ExportTask.copyToUri(ttfPath, uris[0]);
      Log.i('font', 'ok ' + name + ' glyphs=' + records.length.toString());
      return '已导出 ' + name + '（' + records.length.toString() + ' 字，本机生成）';
    } catch (err) {
      Log.e('font', 'failed ' + JSON.stringify(err));
      return (err as Error).message ?? '导出失败，请重试';
    }
  }

  static async exportAll(store: GlyphStore, host: Context | undefined): Promise<string> {
    try {
      const written: number = store.writtenCount();
      if (written === 0) {
        return '还没有写过字';
      }
      const zipPath: string = await store.exportZip();
      const name: string = 'sujian-glyphs-' + Date.now().toString() + '.zip';
      if (host === undefined) {
        return '已打包：' + zipPath;
      }
      const docPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker(host);
      const uris: string[] = await docPicker.save({ newFileNames: [name] });
      if (uris.length === 0) {
        Log.i('export', 'cancelled');
        return '已取消（包仍在应用内）';
      }
      ExportTask.copyToUri(zipPath, uris[0]);
      Log.i('export', 'ok ' + name + ' count=' + written.toString());
      return '已导出原始笔迹 ' + name + '（' + written.toString() + ' 字，私有）';
    } catch (err) {
      Log.e('export', 'failed ' + JSON.stringify(err));
      return '导出失败，请重试';
    }
  }

  private static copyToUri(srcPath: string, uri: string): void {
    const stat = fs.statSync(srcPath);
    const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
    const src = fs.openSync(srcPath, fs.OpenMode.READ_ONLY);
    fs.readSync(src.fd, buffer);
    fs.closeSync(src);
    const dst = fs.openSync(uri, fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
    fs.writeSync(dst.fd, buffer);
    fs.closeSync(dst);
  }
}
