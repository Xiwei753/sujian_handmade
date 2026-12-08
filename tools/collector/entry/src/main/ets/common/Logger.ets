/*
 * 素笺手作 · 运行日志
 * 写一份在 filesDir/logs/sujian.log，超过 512KB 轮转一次；
 * 内存里保留最近 500 行，日志页可以直接看和导出。
 */

import { fileIo as fs } from '@kit.CoreFileKit';

const MAX_RING: number = 500;
const MAX_BYTES: number = 512 * 1024;

export class Log {
  private static dir: string = '';
  private static filePath: string = '';
  private static file: fs.File | null = null;
  private static ring: string[] = [];

  static init(filesDir: string): void {
    if (Log.filePath.length > 0) {
      return;
    }
    try {
      Log.dir = filesDir + '/logs';
      if (!fs.accessSync(Log.dir)) {
        fs.mkdirSync(Log.dir, true);
      }
      Log.filePath = Log.dir + '/sujian.log';
      try {
        const st = fs.statSync(Log.filePath);
        if (st.size > MAX_BYTES) {
          fs.renameSync(Log.filePath, Log.filePath + '.1');
        }
      } catch (err) {
        // 还没有日志文件，正常
      }
      Log.file = fs.openSync(Log.filePath,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.APPEND);
    } catch (err) {
      Log.file = null;
    }
  }

  static i(tag: string, msg: string): void {
    Log.write('I', tag, msg);
  }

  static w(tag: string, msg: string): void {
    Log.write('W', tag, msg);
  }

  static e(tag: string, msg: string): void {
    Log.write('E', tag, msg);
  }

  static recent(max: number): string {
    const start: number = Math.max(0, Log.ring.length - max);
    return Log.ring.slice(start).join('');
  }

  static path(): string {
    return Log.filePath;
  }

  static copyTo(cacheDir: string, name: string): string {
    if (Log.filePath.length === 0) {
      return '';
    }
    const dest: string = cacheDir + '/' + name;
    try {
      fs.copyFileSync(Log.filePath, dest);
      return dest;
    } catch (err) {
      return '';
    }
  }

  private static write(level: string, tag: string, msg: string): void {
    const line: string = new Date().toISOString() + ' ' + level + '/' + tag + ' ' + msg + '\n';
    Log.ring.push(line);
    if (Log.ring.length > MAX_RING) {
      Log.ring.shift();
    }
    if (Log.file !== null) {
      try {
        fs.writeSync(Log.file.fd, line);
      } catch (err) {
        // 写文件失败不影响使用
      }
    }
    console.info('[Sujian] ' + line.trim());
  }
}
