const assert = require('node:assert/strict');
const { readFileSync } = require('node:fs');
const path = require('node:path');
const [modules, sample] = process.argv.slice(2);
const { artDuration, artFrame, editResource, packDraft, parsePack, readDraft } =
  require(path.join(modules, 'HanddrawnPack.js'));
const { recognize } = require(path.join(modules, 'ArtRecognition.js'));
const { GlyphPoint, GlyphStroke } = require(path.join(modules, 'GlyphModel.js'));
const read = (name) => readFileSync(path.join(sample, name), 'utf8');
const pack = parsePack(read('paired.sjart'));
const search = pack.resources[0];
const add = pack.resources[1];
assert.equal(search.id, 'icon.search');
assert.equal(artDuration(search), 1030);
assert.equal(artDuration(add), 0);
assert.equal(search.canvas.width, 960);
assert.notEqual(search.canvas.height, search.canvas.width);
assert.equal(artFrame(search.strokes[1], 500).length, 0, 'pen-up interval is empty');
assert.equal(artFrame(search.strokes[0], 10).length, 2, 'mid-segment frame interpolates');
assert.equal(artFrame(search.strokes[2], 1029).length, 0, 'one-point stroke waits');
assert.equal(artFrame(search.strokes[2], 1030).length, 1, 'one-point stroke is rendered');
for (const stroke of search.strokes) {
  assert.equal(artFrame(stroke, 1030), artFrame(stroke, Infinity), 'final frame equals static geometry');
}
for (const stroke of add.strokes) {
  assert.equal(artFrame(stroke, 0), artFrame(stroke, Infinity), 'static-only geometry shows immediately');
}
assert.throws(() => parsePack(read('missing-id.sjart')));
assert.throws(() => parsePack(read('paired.sjart').replace('"version":1', '"version":9')));
assert.throws(() => parsePack('{"broken":'));
for (let i = 0; i < pack.resources.length; i++) {
  const editable = readDraft(JSON.stringify(editResource(pack, i)));
  assert.deepEqual(JSON.parse(JSON.stringify(packDraft(editable).resources[0])), pack.resources[i], 'native draft roundtrip matches compiler');
}
const base = editResource(pack, 0);
const mk = (coords) => {
  const stroke = new GlyphStroke(0.035);
  stroke.points = coords.map(([x, y], i) => {
    const p = new GlyphPoint(x, y, 0.3 + i * 0.01);
    p.t = i * 12_000_000;
    p.tiltX = 22;
    p.roll = 8;
    return p;
  });
  return stroke;
};
const row = mk([[0.1, 0.2], [0.5, 0.203], [0.9, 0.2]]);
assert.equal(recognize([row]).kind, '线段');
const ellipse = (ry) => mk(Array.from({length: 25}, (_, i) => [0.45 + 0.25 * Math.cos(i * Math.PI / 12),
  0.4 + ry * Math.sin(i * Math.PI / 12)]));
assert.equal(recognize([ellipse(0.25)]).kind, '圆');
assert.equal(recognize([ellipse(0.14)]).kind, '椭圆');
assert.equal(recognize([mk([[0.1, 0.1], [0.3, 0.1], [0.6, 0.1], [0.6, 0.3], [0.6, 0.45],
  [0.3, 0.45], [0.1, 0.45], [0.1, 0.3], [0.1, 0.1]])]).kind, '矩形');
assert.equal(recognize([row, mk([[0.65, 0.02], [0.897, 0.202], [0.65, 0.38]])]).kind, '箭头');
assert.equal(recognize([mk([[0.11,0.19],[0.4,0.15],[0.69,0.16],[0.57,0.33],
  [0.33,0.49], [0.18,0.35], [0.12,0.19]])]).kind, '闭合轮廓');
assert.equal(recognize([mk([[0.5, 0.4]])]), null);
base.source.strokes = [row];
const raw = JSON.parse(JSON.stringify(base.source.strokes));
base.source.refinedStrokes = recognize(base.source.strokes).strokes;
const fitted = packDraft(base).resources[0];
assert.deepEqual(JSON.parse(JSON.stringify(fitted.source.strokes)), raw, 'fitting preserves stylus samples');
assert.equal(fitted.strokes[0].points.length, 2);
base.source.refinedStrokes = undefined;
assert.equal(packDraft(base).resources[0].strokes[0].points.length, 3);
console.log('PASS: native model compile/import, static/dynamic frame parity, 5 recognition types, rejection, stylus preservation');
