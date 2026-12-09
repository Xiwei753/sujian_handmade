#!/usr/bin/env python3
"""素笺手作 · 笔迹回放

按每个采样点的时间戳逐帧画出来，导出 GIF / MP4 / 采样拼图。
数据来自采集器导出的 uXXXX.json，或 examples/synthetic-glyphs/ 的合成样本。

用法：
    python3 replay.py --input examples/synthetic-glyphs/u0030.json --gif out/0.gif --mp4 out/0.mp4 --sheet out/0-sheet.png
"""

from __future__ import annotations

import argparse
from bisect import bisect_right
import json
import math
import shutil
import subprocess
from pathlib import Path

from PIL import Image, ImageDraw

from dynamic_font import read_glyph

PAPER = '#F7F5F0'
INK = '#2F2A24'


def load_record(path: str) -> dict:
    data = json.loads(Path(path).read_text(encoding='utf-8'))
    if isinstance(data, list):
        data = data[0]
    for stroke in data.get('strokes') or []:
        stroke['points'] = sorted(stroke.get('points') or [], key=lambda p: float(p.get('t', 0) or 0))
    return data


def _points(record: dict):
    for stroke in record.get('strokes') or []:
        for p in stroke.get('points') or []:
            yield p


def _time_range(record: dict):
    ts = [float(p.get('t', 0)) for p in _points(record)]
    if not ts:
        return 0.0, 0.0
    return min(ts), max(ts)


def _width(stroke: dict, press: float, inner: float) -> float:
    base = float(stroke.get('width', 0.05))
    return max(1.0, base * (0.4 + 0.6 * min(max(press, 0.0), 1.0)) * inner)


def draw_at(record: dict, t: float, size: int = 640, margin: int = 50) -> Image.Image:
    im = Image.new('RGB', (size, size), PAPER)
    d = ImageDraw.Draw(im)
    inner = size - 2 * margin

    def px(x: float, y: float):
        return (margin + x * inner, margin + y * inner)

    for stroke in record.get('strokes') or []:
        pts = stroke.get('points') or []
        if not pts:
            continue
        prev = None
        for p in pts:
            if float(p.get('t', 0)) > t:
                break
            cur = px(float(p['x']), float(p['y']))
            press = float(p.get('pressure', 1.0))
            if prev is not None:
                w = (_width(stroke, prev[2], inner) + _width(stroke, press, inner)) / 2.0
                d.line([prev[0], cur], fill=INK, width=int(round(w)))
                rr = max(1.0, w / 2.0)
                d.ellipse([prev[0][0] - rr, prev[0][1] - rr, prev[0][0] + rr, prev[0][1] + rr], fill=INK)
            prev = (cur, p, press)
        if prev is not None:
            rr = max(1.0, _width(stroke, prev[2], inner) / 2.0)
            d.ellipse([prev[0][0] - rr, prev[0][1] - rr, prev[0][0] + rr, prev[0][1] + rr], fill=INK)
    return im


def _stroke_outline(stroke: dict):
    from shapely import Polygon, make_valid
    # The emitted rings have TrueType winding; accumulate signed areas as geometry.
    # A stroke may have more than one disconnected exterior with its own holes.
    from shapely.ops import unary_union
    outside, holes = [], []
    for ring in stroke['contours']:
        signed_area = sum(x1*y2 - x2*y1 for (x1, y1), (x2, y2) in zip(ring, ring[1:] + ring[:1]))
        (outside if signed_area < 0 else holes).append(make_valid(Polygon(ring)))
    return unary_union(outside).difference(unary_union(holes))


def _revealed_ink(stroke: dict, outline, t: float):
    from shapely import Point, Polygon
    from shapely.ops import unary_union

    if t < stroke['startMs']:
        return Polygon()
    if t >= stroke['endMs'] or len(stroke['samples']) == 1:
        return outline

    samples = stroke['samples']
    count = bisect_right([p[2] for p in samples], t)
    left = stroke['left'][:count]
    right = stroke['right'][:count]
    x, y, before, radius = samples[count - 1]
    if count < len(samples):
        after = samples[count]
        frac = (t - before) / (after[2] - before)

        def mix(a, b):
            return a + frac * (b - a)

        if frac > 0:
            left.append(tuple(mix(a, b) for a, b in zip(left[-1], stroke['left'][count])))
            right.append(tuple(mix(a, b) for a, b in zip(right[-1], stroke['right'][count])))
        x, y, radius = mix(x, after[0]), mix(y, after[1]), mix(radius, after[3])

    ink = [Point(x, y).buffer(radius, quad_segs=16)]
    if len(left) > 1:
        ink.append(Polygon(left + right[::-1]).buffer(0))
    if stroke['startCap']:
        ink.append(Polygon(stroke['startCap']).buffer(0))
    return outline.intersection(unary_union(ink))


def draw_font_at(upm: int, timeline: dict, outlines: list, t: float,
                 size: int = 640, margin: int = 50) -> Image.Image:
    from shapely.ops import unary_union
    im = Image.new('RGB', (size, size), PAPER)
    draw = ImageDraw.Draw(im)
    scale = (size - 2 * margin) / upm
    baseline = margin + 0.78 * upm * scale

    def px(coords):
        return [(margin + x * scale, baseline - y * scale) for x, y in coords]

    visible = unary_union([_revealed_ink(s, shape, t)
                           for s, shape in zip(timeline['strokes'], outlines)])
    polygons = visible.geoms if hasattr(visible, 'geoms') else [visible]
    for polygon in polygons:
        if polygon.geom_type == 'Polygon' and not polygon.is_empty:
            draw.polygon(px(polygon.exterior.coords), fill=INK)
            for hole in polygon.interiors:
                draw.polygon(px(hole.coords), fill=PAPER)
    return im


def main() -> None:
    parser = argparse.ArgumentParser(description='笔迹回放 → GIF / MP4 / 拼图')
    parser.add_argument('--input', required=True, help='uXXXX.json 或带 SJHW 的 TrueType 字体')
    parser.add_argument('--char', help='回放动态字体时指定一个 Unicode 字符，如 0')
    parser.add_argument('--gif', default='', help='输出 GIF')
    parser.add_argument('--mp4', default='', help='输出 MP4（需要 ffmpeg）')
    parser.add_argument('--sheet', default='', help='输出采样帧拼图')
    parser.add_argument('--size', type=int, default=640, help='画面边长，默认 640')
    parser.add_argument('--frames', type=int, default=48, help='总帧数，默认 48')
    parser.add_argument('--fps', type=int, default=30, help='帧率，默认 30')
    args = parser.parse_args()

    if args.frames < 2 or args.fps < 1 or args.size < 120:
        parser.error('至少需要两帧、正帧率，预览边长至少 120 像素')
    if args.char is not None or Path(args.input).suffix.lower() == '.ttf':
        if not args.char or len(args.char) != 1:
            parser.error('回放动态字体需要 --char 指定一个 Unicode 字符')
        try:
            upm, timeline = read_glyph(args.input, args.char)
        except (OSError, ValueError) as error:
            parser.error(str(error))
        outlines = [_stroke_outline(s) for s in timeline['strokes']]
        duration_ms = timeline['durationMs']
        frames = [draw_font_at(upm, timeline, outlines, i * duration_ms / (args.frames - 1), args.size)
                  for i in range(args.frames)]
    else:
        record = load_record(args.input)
        t0, t1 = _time_range(record)
        span = max(1.0, t1 - t0)
        duration_ms = span / 1e6
        frames = [draw_at(record, t0 + i * span / (args.frames - 1), args.size)
                  for i in range(args.frames)]

    if args.gif:
        Path(args.gif).parent.mkdir(parents=True, exist_ok=True)
        frames[0].save(args.gif, save_all=True, append_images=frames[1:],
                       duration=int(1000 / args.fps), loop=0, disposal=2)
        print('GIF 已生成：%s（%d 帧，%.2fs）' % (args.gif, len(frames), duration_ms / 1000))

    if args.mp4:
        Path(args.mp4).parent.mkdir(parents=True, exist_ok=True)
        tmp = Path(args.mp4).with_suffix('.frames')
        if tmp.exists():
            shutil.rmtree(tmp)
        tmp.mkdir(parents=True)
        for i, frame in enumerate(frames):
            frame.save(tmp / ('f%04d.png' % i))
        if shutil.which('ffmpeg'):
            subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', str(args.fps),
                            '-i', str(tmp / 'f%04d.png'), '-pix_fmt', 'yuv420p',
                            '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2', str(args.mp4)], check=False)
            print('MP4 已生成：%s' % args.mp4)
            shutil.rmtree(tmp)
        else:
            print('没有 ffmpeg，帧图留在：%s' % tmp)

    if args.sheet:
        picks = [int(len(frames) * f) for f in (0.15, 0.3, 0.45, 0.6, 0.75, 0.92)]
        cell = args.size // 2
        cols, rows = 3, 2
        sheet = Image.new('RGB', (cols * cell, rows * cell), PAPER)
        for idx, frame in enumerate(picks):
            small = frames[frame].resize((cell, cell))
            sheet.paste(small, ((idx % cols) * cell, (idx // cols) * cell))
        Path(args.sheet).parent.mkdir(parents=True, exist_ok=True)
        sheet.save(args.sheet)
        print('拼图已生成：%s' % args.sheet)


if __name__ == '__main__':
    main()
