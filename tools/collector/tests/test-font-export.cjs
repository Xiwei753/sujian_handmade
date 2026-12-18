const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const path = require('node:path');
const [modules, sampleDir] = process.argv.slice(2);
const { buildTtf, FontBuildOptions } = require(path.join(modules, 'FontExport.js'));

const u16 = (b, o) => b.readUInt16BE(o);
const i16 = (b, o) => b.readInt16BE(o);
const u32 = (b, o) => b.readUInt32BE(o);

function checksum(b, offset, length) {
  let sum = 0;
  for (let i = 0; i < length; i += 4) {
    let word = 0;
    for (let j = 0; j < 4; j++) {
      word = ((word << 8) | (i + j < length ? b[offset + i + j] : 0)) >>> 0;
    }
    sum = (sum + word) >>> 0;
  }
  return sum >>> 0;
}

function tablesOf(bytes) {
  const b = Buffer.from(bytes);
  assert.equal(u32(b, 0), 0x00010000, 'sfnt version');
  const n = u16(b, 4);
  const tables = new Map();
  let lastTag = '';
  for (let i = 0; i < n; i++) {
    const p = 12 + i * 16;
    const tag = b.toString('latin1', p, p + 4);
    assert.ok(tag > lastTag, 'table tags sorted: ' + tag);
    lastTag = tag;
    const sum = u32(b, p + 4);
    const offset = u32(b, p + 8);
    const length = u32(b, p + 12);
    assert.equal(offset % 4, 0, tag + ' offset aligned');
    assert.ok(offset + length <= b.length, tag + ' length in file');
    let checkBytes = b.subarray(offset, offset + length);
    if (tag === 'head') {
      checkBytes = Buffer.from(checkBytes);
      checkBytes.fill(0, 8, 12);
    }
    assert.equal(checksum(checkBytes, 0, checkBytes.length), sum, tag + ' checksum');
    tables.set(tag, { offset, length });
  }
  assert.equal(checksum(b, 0, b.length), 0xb1b0afba, 'whole-font checksum');
  return { b, tables };
}

function format4Map(cmap, offset) {
  assert.equal(u16(cmap, offset), 4, 'format 4');
  const length = u16(cmap, offset + 2);
  const segCount = u16(cmap, offset + 6) / 2;
  let pow2 = 1;
  while (pow2 * 2 <= segCount) {
    pow2 *= 2;
  }
  assert.equal(u16(cmap, offset + 8), pow2 * 2, 'format 4 searchRange');
  assert.equal(u16(cmap, offset + 10), Math.log2(pow2), 'format 4 entrySelector');
  assert.equal(u16(cmap, offset + 12), segCount * 2 - pow2 * 2, 'format 4 rangeShift');
  const endBase = offset + 14;
  const startBase = endBase + segCount * 2 + 2;
  const deltaBase = startBase + segCount * 2;
  const rangeBase = deltaBase + segCount * 2;
  const map = new Map();
  for (let i = 0; i < segCount; i++) {
    const end = u16(cmap, endBase + i * 2);
    const start = u16(cmap, startBase + i * 2);
    const delta = i16(cmap, deltaBase + i * 2);
    assert.equal(u16(cmap, rangeBase + i * 2), 0, 'idRangeOffset zero');
    if (start === 0xffff) {
      continue;
    }
    for (let cp = start; cp <= end; cp++) {
      map.set(cp, (cp + delta) & 0xffff);
    }
  }
  assert.equal(u16(cmap, endBase + segCount * 2), 0, 'reservedPad');
  assert.equal(offset + length, rangeBase + segCount * 2, 'format 4 length');
  return { map, length };
}

function format12Map(cmap, offset) {
  assert.equal(u16(cmap, offset), 12, 'format 12');
  const length = u32(cmap, offset + 4);
  const groups = u32(cmap, offset + 12);
  assert.equal(length, 16 + groups * 12, 'format 12 length');
  const map = new Map();
  for (let i = 0; i < groups; i++) {
    const p = offset + 16 + i * 12;
    const start = u32(cmap, p);
    const end = u32(cmap, p + 4);
    const gid = u32(cmap, p + 8);
    for (let cp = start; cp <= end; cp++) {
      map.set(cp, gid + (cp - start));
    }
  }
  return { map, length };
}

function decodeUtf16be(b, offset, length) {
  let out = '';
  for (let i = 0; i < length; i += 2) {
    out += String.fromCharCode((b[offset + i] << 8) | b[offset + i + 1]);
  }
  return out;
}

function namesOf(b) {
  const t = tablesOf(b).tables.get('name');
  const data = b.subarray(t.offset, t.offset + t.length);
  const count = u16(data, 2);
  const stringOffset = u16(data, 4);
  const map = new Map();
  for (let i = 0; i < count; i++) {
    const p = 6 + i * 12;
    const nameId = u16(data, p + 6);
    const length = u16(data, p + 8);
    const offset = u16(data, p + 10);
    assert.equal(u16(data, p), 3, 'Windows name record');
    assert.equal(u16(data, p + 2), 1, 'Unicode BMP encoding');
    assert.equal(u16(data, p + 4), 0x0409, 'en-US');
    map.set(nameId, decodeUtf16be(data, stringOffset + offset, length));
  }
  return map;
}

function glyphsOf(b, tableMap) {
  const glyf = tableMap.get('glyf');
  const loca = tableMap.get('loca');
  const maxp = tableMap.get('maxp');
  const numGlyphs = u16(b, maxp.offset + 4);
  const offsets = [];
  for (let i = 0; i <= numGlyphs; i++) {
    offsets.push(u32(b, loca.offset + i * 4));
  }
  assert.equal(loca.length, (numGlyphs + 1) * 4, 'long loca entry count');
  const glyphs = [];
  for (let g = 0; g < numGlyphs; g++) {
    const start = glyf.offset + offsets[g];
    const length = offsets[g + 1] - offsets[g];
    assert.ok(length >= 0, 'loca monotonic');
    if (length === 0) {
      glyphs.push(null);
      continue;
    }
    const end = start + length;
    const contours = i16(b, start);
    assert.ok(contours >= 0, 'simple glyph');
    const bbox = [i16(b, start + 2), i16(b, start + 4), i16(b, start + 6), i16(b, start + 8)];
    let p = start + 10;
    const ends = [];
    for (let c = 0; c < contours; c++) {
      ends.push(u16(b, p));
      p += 2;
    }
    const pointCount = contours === 0 ? 0 : ends[contours - 1] + 1;
    const instructions = u16(b, p);
    p += 2 + instructions;
    const flags = [];
    while (flags.length < pointCount) {
      const flag = b[p++];
      flags.push(flag);
      if (flag & 0x08) {
        const repeat = b[p++];
        for (let r = 0; r < repeat; r++) {
          flags.push(flag);
        }
      }
    }
    assert.ok(flags.every((f) => f === 0x01), 'on-curve long deltas');
    const xs = [];
    let x = 0;
    for (let i = 0; i < pointCount; i++) {
      x += i16(b, p);
      p += 2;
      xs.push(x);
    }
    const ys = [];
    let y = 0;
    for (let i = 0; i < pointCount; i++) {
      y += i16(b, p);
      p += 2;
      ys.push(y);
    }
    assert.deepEqual([Math.min(...xs), Math.min(...ys), Math.max(...xs), Math.max(...ys)],
      [bbox[0], bbox[1], bbox[2], bbox[3]], 'glyph bbox matches points');
    assert.ok(end <= b.length, 'glyph in file');
    assert.ok(end - p <= 1, 'glyph padding only');
    glyphs.push({ contours, bbox, ends, pointCount, xs, ys });
  }
  return glyphs;
}

function timelineOf(b, tableMap) {
  const t = tableMap.get('SJHW');
  assert.ok(t, 'SJHW exists');
  const data = b.subarray(t.offset, t.offset + t.length);
  assert.equal(u16(data, 0), 1, 'SJHW major');
  assert.equal(u16(data, 2), 0, 'SJHW minor');
  const count = u32(data, 4);
  const payloadBase = 8 + count * 12;
  const out = new Map();
  const fields = ['startMs', 'endMs', 'contours', 'samples', 'left', 'right', 'startCap', 'endCap'];
  for (let i = 0; i < count; i++) {
    const p = 8 + i * 12;
    const code = u32(data, p);
    const offset = u32(data, p + 4);
    const length = u32(data, p + 8);
    assert.ok(offset >= payloadBase && offset + length <= data.length, 'SJHW payload in bounds');
    const glyph = JSON.parse(data.toString('utf8', offset, offset + length));
    assert.deepEqual(Object.keys(glyph).sort(), ['durationMs', 'strokes']);
    assert.ok(Array.isArray(glyph.strokes) && glyph.strokes.length > 0);
    let previousEnd = 0;
    for (const stroke of glyph.strokes) {
      assert.deepEqual(Object.keys(stroke).sort(), fields.slice().sort());
      assert.ok(stroke.startMs >= 0 && stroke.startMs <= stroke.endMs);
      assert.ok(stroke.endMs <= glyph.durationMs + 1e-6);
      assert.ok(stroke.endMs >= previousEnd - 1e-6, 'stroke times monotonic');
      previousEnd = stroke.endMs;
      assert.ok(Array.isArray(stroke.contours) && stroke.contours.length > 0);
      for (const contour of stroke.contours) {
        assert.ok(contour.length >= 3 && contour.every((pt) => pt.length === 2));
      }
      assert.ok(stroke.samples.length > 0);
      let previousSample = stroke.startMs;
      for (const sample of stroke.samples) {
        assert.equal(sample.length, 4);
        assert.ok(sample[2] >= previousSample - 1e-6 && sample[2] <= stroke.endMs + 1e-6);
        previousSample = sample[2];
      }
      assert.equal(stroke.left.length, stroke.samples.length);
      assert.equal(stroke.right.length, stroke.samples.length);
      assert.ok(Array.isArray(stroke.startCap));
      assert.ok(Array.isArray(stroke.endCap));
    }
    out.set(code, glyph);
  }
  return out;
}

function build(records, options) {
  return Buffer.from(buildTtf(records, options));
}

const records = [
  JSON.parse(readFileSync(path.join(sampleDir, 'u0030.json'), 'utf8')),
  JSON.parse(readFileSync(path.join(sampleDir, 'u0031.json'), 'utf8')),
  { ch: '😀', strokes: [{ width: 0.08, points: [
    { x: 0.25, y: 0.3, pressure: 0.8, t: 0 },
    { x: 0.7, y: 0.65, pressure: 0.6, t: 50000000 },
  ] }] },
];
const options = new FontBuildOptions();
options.familyName = '我的手写体';
options.author = '';
options.licenseText = 'SIL OFL 1.1';
options.weight = 1.5;
options.dynamic = true;
const bytes = build(records, options);
const { b, tables } = tablesOf(bytes);
for (const tag of ['OS/2', 'SJHW', 'cmap', 'glyf', 'head', 'hhea', 'hmtx', 'loca', 'maxp', 'name', 'post']) {
  assert.ok(tables.has(tag), 'table ' + tag);
}
assert.equal(u16(b, tables.get('head').offset + 18), 1000, 'unitsPerEm');
assert.equal(i16(b, tables.get('head').offset + 50), 1, 'long loca');
assert.equal(u16(b, tables.get('maxp').offset + 4), 4, 'numGlyphs');
assert.equal(tables.get('OS/2').length, 96);
assert.equal(tables.get('hhea').length, 36);
assert.equal(tables.get('post').length, 32);

const cmapT = tables.get('cmap');
const cmap = b.subarray(cmapT.offset, cmapT.offset + cmapT.length);
const cmapCount = u16(cmap, 2);
let f4 = null;
let f12 = null;
const cmapRecords = [];
for (let i = 0; i < cmapCount; i++) {
  const p = 4 + i * 8;
  const platform = u16(cmap, p);
  const encoding = u16(cmap, p + 2);
  const offset = u32(cmap, p + 4);
  cmapRecords.push([platform, encoding, u16(cmap, offset)]);
  if (platform === 3 && encoding === 1) {
    f4 = format4Map(cmap, offset);
  }
  if (platform === 3 && encoding === 10) {
    f12 = format12Map(cmap, offset);
  }
}
assert.deepEqual(cmapRecords, [[0, 3, 4], [0, 4, 12], [3, 1, 4], [3, 10, 12]]);
assert.ok(f4, 'BMP cmap');
assert.equal(f4.map.get(0x30), 1);
assert.equal(f4.map.get(0x31), 2);
assert.equal(f4.map.has(0x1f600), false, 'non-BMP not in format 4');
assert.ok(f12, 'non-BMP cmap');
assert.equal(f12.map.get(0x1f600), 3);

const names = namesOf(b);
assert.equal(names.get(1), '我的手写体');
assert.equal(names.get(2), 'Regular');
assert.equal(names.get(13), 'SIL OFL 1.1');
assert.equal(names.has(0), false, 'empty author does not invent copyright');
assert.match(names.get(6), /^[A-Za-z0-9-]+$/, 'PostScript name is ASCII');

const glyphs = glyphsOf(b, tables);
assert.equal(glyphs[0], null, '.notdef is empty');
assert.ok(glyphs[1].pointCount > 0 && glyphs[1].contours > 1, 'overlapping stroke contours');
assert.deepEqual(glyphs[1].bbox, [248, 65, 752, 701], 'matches compiler bounds for 0');
assert.deepEqual(glyphs[2].bbox, [357, 98, 549, 693], 'matches compiler bounds for 1');
assert.ok(glyphs[3].pointCount > 0, 'non-BMP glyph');

const timeline = timelineOf(b, tables);
assert.equal(timeline.size, 3);
assert.ok(timeline.get(0x30).strokes.length === 1);
assert.ok(timeline.get(0x31).strokes.length === 2);
assert.ok(timeline.get(0x1f600).durationMs >= 50);
assert.ok(timeline.get(0x31).strokes[1].startMs >= timeline.get(0x31).strokes[0].endMs);

const noDynamic = new FontBuildOptions();
noDynamic.dynamic = false;
noDynamic.familyName = 'Test Hand';
noDynamic.author = 'Tester';
const plain = build(records.slice(0, 2), noDynamic);
const plainTables = tablesOf(plain).tables;
assert.equal(plainTables.has('SJHW'), false, 'SJHW optional');
const plainNames = namesOf(plain);
assert.equal(plainNames.get(0), 'Copyright Tester');
assert.equal(plainNames.get(6), 'TestHand-Regular');

assert.throws(() => build([], new FontBuildOptions()), /没有找到可用的字形/);

const onePoint = { ch: '·', strokes: [{ width: 0.1, points: [
  { x: 0.5, y: 0.5, pressure: 0.5, t: 0 },
] }] };
const dotBytes = build([onePoint], new FontBuildOptions());
const dotTables = tablesOf(dotBytes).tables;
const dotGlyphs = glyphsOf(dotBytes, dotTables);
assert.ok(dotGlyphs[1] && dotGlyphs[1].pointCount >= 64, 'single point becomes a dot');
const dotTimeline = timelineOf(dotBytes, dotTables);
assert.ok(dotTimeline.get(0x00b7).strokes[0].endCap.length === 0, 'dot has only a start cap');
assert.ok(dotTimeline.get(0x00b7).strokes[0].startCap.length > 0);

console.log('PASS: native TTF tables/checksums, cmap 4+12, names, glyph outlines, SJHW timeline, optional dynamic table');
