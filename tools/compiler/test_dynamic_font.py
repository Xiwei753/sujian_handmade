"""End-to-end checks for the collector JSON -> TTF -> preview contract."""
from __future__ import annotations

from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import zipfile

from fontTools.ttLib import TTFont
from PIL import Image, ImageFont
from PIL.ImageChops import difference

from build_font import UPM, build_font, load_glyphs
from dynamic_font import ENTRY, HEADER, add_table, read_glyph
from replay import _stroke_outline, draw_font_at

HERE = Path(__file__).resolve().parent
SAMPLES = HERE.parents[1] / 'examples' / 'synthetic-glyphs'


class DynamicFontTest(unittest.TestCase):
    def test_synthetic_zip_static_parity_and_replay(self):
        with tempfile.TemporaryDirectory() as tmp:
            tmp = Path(tmp)
            archive = tmp / 'sample.zip'
            with zipfile.ZipFile(archive, 'w') as out:
                for sample in sorted(SAMPLES.glob('*.json')):
                    out.write(sample, 'export/' + sample.name)
            base = tmp / 'plain.ttf'
            extended = tmp / 'extended.ttf'
            cmd = [sys.executable, str(HERE / 'build_font.py'), '--input', str(archive),
                   '--taper', '--speed-ink', '--tilt-ink',
                   '--author', 'Synthetic test fixture']
            subprocess.run(cmd + ['--output', str(base)], check=True, capture_output=True)
            subprocess.run(cmd + ['--output', str(extended), '--dynamic',
                                  '--license', 'Test license', '--license-url', 'https://example.org'],
                           check=True, capture_output=True)
            with TTFont(base) as a, TTFont(extended) as b:
                self.assertNotIn('SJHW', a)
                self.assertIn('SJHW', b)
                for table in ['cmap', 'glyf', 'hmtx']:
                    self.assertEqual(a.getTableData(table), b.getTableData(table), table)
                sjhw = b.getTableData('SJHW')
                self.assertEqual(HEADER.unpack_from(sjhw), (1, 0, 2))
                indexes = [ENTRY.unpack_from(sjhw, HEADER.size + i * ENTRY.size) for i in range(2)]
                self.assertEqual([item[0] for item in indexes], [ord('0'), ord('1')])
                self.assertEqual(indexes[0][1], HEADER.size + 2 * ENTRY.size)
                self.assertEqual(indexes[-1][1] + indexes[-1][2], len(sjhw))
                self.assertEqual(b['name'].getDebugName(9), 'Synthetic test fixture')
                self.assertEqual(b['name'].getDebugName(13), 'Test license')
                self.assertEqual(b['name'].getDebugName(14), 'https://example.org')
            timeline = read_glyph(extended, '0')[1]
            self.assertEqual(set(timeline), {'durationMs', 'strokes'})
            for stroke in timeline['strokes']:
                self.assertEqual(set(stroke), {
                    'startMs', 'endMs', 'contours', 'samples', 'left', 'right',
                    'startCap', 'endCap',
                })
            for ch in ['0', '1']:
                self.assertEqual(bytes(ImageFont.truetype(base, 160).getmask(ch)),
                                 bytes(ImageFont.truetype(extended, 160).getmask(ch)))
                upm, glyph = read_glyph(extended, ch)
                self.assertEqual(upm, UPM)
                src = load_glyphs(str(archive))[ch]['strokes']
                self.assertEqual(len(src), len(glyph['strokes']))
                origin = src[0]['points'][0]['t']
                for stroke, raw in zip(glyph['strokes'], src):
                    origin_start = raw['points'][0]['t']
                    origin_end = raw['points'][-1]['t']
                    self.assertAlmostEqual(stroke['startMs'], (origin_start - origin) / 1e6)
                    self.assertAlmostEqual(stroke['endMs'], (origin_end - origin) / 1e6)
                    self.assertEqual(len(stroke['samples']), len(stroke['left']))
                    self.assertEqual(len(stroke['samples']), len(stroke['right']))
                outlines = [_stroke_outline(stroke) for stroke in glyph['strokes']]
                start = draw_font_at(upm, glyph, outlines, 0, 240)
                end = draw_font_at(upm, glyph, outlines, glyph['durationMs'], 240)
                self.assertIsNotNone(difference(start, end).getbbox())
            clip = tmp / '1.gif'
            subprocess.run([sys.executable, str(HERE / 'replay.py'), '--input', str(extended),
                            '--char', '1', '--gif', str(clip), '--size', '240', '--frames', '20'],
                           check=True, capture_output=True)
            with Image.open(clip) as gif:
                self.assertGreater(gif.n_frames, 2)

    def test_build_font_ignores_capture_metadata(self):
        record = {
            'ch': 'A',
            'updatedAt': 1_796_820_923_692,
            'device': 'private-capture-device',
            'strokes': [{
                'width': 0.06,
                'points': [
                    {'x': 0.3, 'y': 0.4, 'pressure': 0.5, 't': 5_000_000_000},
                    {'x': 0.4, 'y': 0.4, 'pressure': 0.6, 't': 5_030_000_000},
                    {'x': 0.5, 'y': 0.4, 'pressure': 0.7, 't': 5_060_000_000},
                ],
            }],
        }
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'meta.ttf'
            build_font({'A': record}, path, 'Meta test', dynamic=True)
            with TTFont(path) as font:
                data = font.getTableData('SJHW')
            self.assertNotIn(b'updatedAt', data)
            self.assertNotIn(b'private-capture-device', data)
            timeline = read_glyph(path, 'A')[1]
            self.assertLess(timeline['durationMs'], 1000)

    def test_dynamic_table_rejects_non_public_fields(self):
        stroke = {
            'startMs': 0, 'endMs': 0, 'contours': [], 'samples': [[0, 0, 0, 1]],
            'left': [[0, 0]], 'right': [[0, 0]], 'startCap': [], 'endCap': [],
        }
        glyph = {'durationMs': 0, 'strokes': [stroke], 'capturedAt': 123}
        with self.assertRaises(ValueError):
            add_table(TTFont(), {ord('0'): glyph})
        stroke['samples'] = [[0, 0, 9_999_999, 1]]
        with self.assertRaises(ValueError):
            add_table(TTFont(), {ord('0'): {'durationMs': 1, 'strokes': [stroke]}})

    def test_single_sample_supplementary_plane(self):
        ch = '𰻝'
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / 'dot.ttf'
            build_font({ch: {'strokes': [{
                'width': 0.06, 'points': [{'x': .4, 'y': .4, 't': 123_000_000}]
            }]}}, path, 'Synthetic test', dynamic=True)
            with TTFont(path) as font:
                self.assertIn(ord(ch), font.getBestCmap())
                self.assertIsNone(font['name'].getDebugName(13))
            upm, timeline = read_glyph(path, ch)
            self.assertEqual(upm, UPM)
            self.assertEqual(timeline['durationMs'], 0)
            stroke = timeline['strokes'][0]
            self.assertEqual(len(stroke['samples']), 1)
            self.assertEqual(stroke['contours'], [stroke['startCap']])
            self.assertFalse(stroke['endCap'])


if __name__ == '__main__':
    unittest.main()
