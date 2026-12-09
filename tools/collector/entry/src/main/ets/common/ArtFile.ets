import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { ART_MAX_BYTES } from '../model/HanddrawnPack';

export function readArtFile(uri: string): string {
  const file: fs.File = fs.openSync(uri, fs.OpenMode.READ_ONLY);
  try {
    const size: number = fs.statSync(file.fd).size;
    if (size <= 0 || size > ART_MAX_BYTES) {
      throw new Error('资源文件为空或超过 8 MiB');
    }
    const buffer: ArrayBuffer = new ArrayBuffer(size);
    const count: number = fs.readSync(file.fd, buffer);
    if (count !== size) {
      throw new Error('资源读取不完整');
    }
    return util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(new Uint8Array(buffer));
  } finally {
    fs.closeSync(file);
  }
}

export function encodeArtFile(text: string): Uint8Array {
  const bytes: Uint8Array = new util.TextEncoder().encodeInto(text);
  if (bytes.byteLength > ART_MAX_BYTES) {
    throw new Error('资源文件超过 8 MiB');
  }
  return bytes;
}

export function writeArtFile(path: string, bytes: Uint8Array, create: boolean): void {
  const file: fs.File = fs.openSync(path, fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC |
    (create ? fs.OpenMode.CREATE : 0));
  try {
    if (fs.writeSync(file.fd, bytes.buffer as ArrayBuffer) !== bytes.byteLength) {
      throw new Error('资源写入不完整');
    }
  } finally {
    fs.closeSync(file);
  }
}
