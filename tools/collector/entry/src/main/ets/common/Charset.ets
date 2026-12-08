/*
 * 素笺手作 · 字表
 * 数字、大写字母、小写字母 + 通用规范汉字表三级全表。
 */

import { LEVEL1, LEVEL2, LEVEL3 } from './GscLevels';

export class CharGroup {
  key: string;
  title: string;
  hint: string;
  chars: string[];

  constructor(key: string, title: string, hint: string, chars: string[]) {
    this.key = key;
    this.title = title;
    this.hint = hint;
    this.chars = chars;
  }
}

const DIGITS: string = '0123456789';
const UPPER: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const LOWER: string = 'abcdefghijklmnopqrstuvwxyz';

function toChars(text: string): string[] {
  const out: string[] = [];
  let i: number = 0;
  while (i < text.length) {
    const code: number | undefined = text.codePointAt(i);
    if (code === undefined) {
      break;
    }
    const ch: string = String.fromCodePoint(code);
    out.push(ch);
    i += ch.length;
  }
  return out;
}

export function buildCharGroups(): CharGroup[] {
  return [
    new CharGroup('digit', '数字', '0 – 9', toChars(DIGITS)),
    new CharGroup('upper', '大写字母', 'A – Z', toChars(UPPER)),
    new CharGroup('lower', '小写字母', 'a – z', toChars(LOWER)),
    new CharGroup('t1', '一级字表', '3500 字 · 常用', toChars(LEVEL1)),
    new CharGroup('t2', '二级字表', '3000 字 · 印刷辞书', toChars(LEVEL2)),
    new CharGroup('t3', '三级字表', '1605 字 · 人名地名', toChars(LEVEL3))
  ];
}
