#!/usr/bin/env python3
"""素笺手作 · 字形包 → TrueType 字体

读取平板采集器导出的 zip（或解压后的目录），把每笔的「中心线 + 笔宽」扩成轮廓，
再组装成 .ttf。基线、x 高度等参数和采集器里的辅助线保持一致。

用法：
    python3 build_font.py --input ~/sujian-private/glyphs/samples --output fonts/SujianHand-Regular.ttf
    python3 build_font.py --input sujian-glyphs.zip --output out/x.ttf --preview out/preview.png

输入可以是任意私有目录或采集器导出的 zip；构建器只读输入，不改写原始记录。
"""

from __future__ import annotations

import argparse
import json
import math
import zipfile
from dataclasses import dataclass
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely.geometry import MultiPolygon, Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

from ink_geometry import pressure_radius, stroke_start_ns
from dynamic_font import add_table

UPM = 1000
# 采集器书写格里的基线位置（纵向 0 在格子顶部、1 在底部）
BASELINE = 0.88
# 常用拉丁字母参考高度（只用于预览，不影响轮廓）
CAP_HEIGHT = 0.70


def load_glyphs(source: str) -> dict[str, dict]:
    """从 zip 或目录读取字形 JSON，返回 {字符: 记录}。"""
    glyphs: dict[str, dict] = {}
    path = Path(source)
    if path.is_dir():
        for file in sorted(path.glob('*.json')):
            if file.name == 'meta.json':
                continue
            glyphs.update(_parse_one(file.read_text(encoding='utf-8')))
    else:
        with zipfile.ZipFile(path) as archive:
            for name in archive.namelist():
                if not name.endswith('.json') or name.endswith('meta.json'):
                    continue
                glyphs.update(_parse_one(archive.read(name).decode('utf-8')))
    return glyphs


def normalize_record(record: dict) -> dict:
    """按时间戳重排笔画内的点：历史点在部分设备上是倒序返回的。"""
    for stroke in record.get('strokes') or []:
        pts = stroke.get('points') or []
        pts.sort(key=lambda p: float(p.get('t', 0) or 0))
        stroke['points'] = pts
    return record


def _parse_one(text: str) -> dict[str, dict]:
    try:
        record = json.loads(text)
    except json.JSONDecodeError:
        return {}
    ch = record.get('ch') or ''
    strokes = record.get('strokes') or []
    if not isinstance(ch, str) or len(ch) != 1 or 0xD800 <= ord(ch) <= 0xDFFF or not strokes:
        return {}
    return {ch: normalize_record(record)}


def _to_font_xy(x: float, y: float) -> tuple[float, float]:
    return x * UPM, (BASELINE - y) * UPM


@dataclass(frozen=True)
class InkSample:
    xy: tuple[float, float]
    radius: float
    tilt_x: float
    tilt_y: float
    time_ns: int


@dataclass(frozen=True)
class StrokeGeometry:
    shape: object
    samples: list[InkSample]
    left: list[tuple[float, float]]
    right: list[tuple[float, float]]
    start_cap: object
    end_cap: object | None
    end_ns: int


def _stroke_geometry(stroke: dict, weight: float = 1.0, taper: bool = False,
                     speed_ink: bool = False, tilt_ink: bool = False) -> StrokeGeometry | None:
    """共享笔画几何；降噪不改写保留的采样时刻。"""
    points = stroke.get('points') or []
    width = float(stroke.get('width') or 0.0) * weight
    if width <= 0.0006 or not points:
        return None

    raw = []
    for p in points:
        press = p.get('pressure', 1.0)
        press = float(press) if isinstance(press, (int, float)) else 1.0
        r = max(pressure_radius(width, press) * UPM, 0.35)
        speed = p.get('speed', 0.0)
        speed = float(speed) if isinstance(speed, (int, float)) else 0.0
        tilt_x = p.get('tiltX', 0.0)
        tilt_y = p.get('tiltY', 0.0)
        tilt_x = float(tilt_x) if isinstance(tilt_x, (int, float)) else 0.0
        tilt_y = float(tilt_y) if isinstance(tilt_y, (int, float)) else 0.0
        if speed_ink and speed > 0:
            # 快笔收细：速度到 6 格宽/秒时只剩 60%
            r *= max(0.6, 1.0 - 0.4 * min(speed, 6.0) / 6.0)
        raw.append(InkSample(_to_font_xy(float(p['x']), float(p['y'])), r, tilt_x, tilt_y,
                             int(p.get('t') or 0)))

    clean = []
    for item in raw:
        if not clean or math.dist(item.xy, clean[-1].xy) > 0.6:
            clean.append(item)
    if not clean:
        return None
    if len(clean) == 1:
        dot = Point(clean[0].xy).buffer(clean[0].radius, quad_segs=16)
        xy = clean[0].xy
        return StrokeGeometry(dot, clean, [xy], [xy], dot, None, raw[-1].time_ns)

    n = len(clean)
    if n >= 5:
        # 平滑中心线与半径：去掉采样噪声，避免大字号下轮廓发毛
        win = 2
        smoothed = []
        for i in range(n):
            a = max(0, i - win)
            b = min(n, i + win + 1)
            cnt = b - a
            sx = sum(clean[j].xy[0] for j in range(a, b)) / cnt
            sy = sum(clean[j].xy[1] for j in range(a, b)) / cnt
            sr = sum(clean[j].radius for j in range(a, b)) / cnt
            smoothed.append(InkSample((sx, sy), sr, clean[i].tilt_x, clean[i].tilt_y,
                                      clean[i].time_ns))
        clean = smoothed

    if taper and n >= 3:
        # 起笔/收笔收锋：两端半径压到 45%，中间 12% 长度内恢复
        dists = [0.0]
        for i in range(1, n):
            dists.append(dists[-1] + math.dist(clean[i].xy, clean[i - 1].xy))
        total = dists[-1] or 1.0
        for i in range(n):
            edge = min(dists[i], total - dists[i]) / total
            if edge < 0.12:
                sample = clean[i]
                clean[i] = InkSample(sample.xy, sample.radius * (0.45 + 0.55 * edge / 0.12),
                                     sample.tilt_x, sample.tilt_y, sample.time_ns)

    # 侧锋：笔身倾斜时，笔尖接触面是椭圆，法线方向的有效半径随方向变化
    tilt_u = None
    tilt_s = 0.0
    if tilt_ink and n >= 2:
        ux = 0.0
        uy = 0.0
        for item in clean:
            ux += math.sin(math.radians(item.tilt_x))
            uy += math.sin(math.radians(item.tilt_y))
        mag = math.hypot(ux / n, uy / n)
        if mag > 0.05:
            tilt_u = (ux / n / mag, uy / n / mag)
            tilt_s = min(1.0, mag)

    left = []
    right = []
    for i in range(n):
        x, y = clean[i].xy
        r = clean[i].radius
        if i == 0:
            dx = clean[1].xy[0] - x
            dy = clean[1].xy[1] - y
        elif i == n - 1:
            dx = x - clean[-2].xy[0]
            dy = y - clean[-2].xy[1]
        else:
            dx = clean[i + 1].xy[0] - clean[i - 1].xy[0]
            dy = clean[i + 1].xy[1] - clean[i - 1].xy[1]
        ln = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / ln, dx / ln
        if tilt_u is not None:
            ux, uy = tilt_u
            major = r * (1.0 + 0.7 * tilt_s)
            minor = r * (1.0 - 0.45 * tilt_s)
            along = nx * ux + ny * uy
            across = nx * (-uy) + ny * ux
            r = math.sqrt((major * along) ** 2 + (minor * across) ** 2)
        left.append((x + nx * r, y + ny * r))
        right.append((x - nx * r, y - ny * r))

    band = Polygon(left + right[::-1])
    if not band.is_valid:
        band = band.buffer(0)
    start_cap = Point(clean[0].xy).buffer(clean[0].radius, quad_segs=16)
    end_cap = Point(clean[-1].xy).buffer(clean[-1].radius, quad_segs=16)
    return StrokeGeometry(unary_union([band, start_cap, end_cap]), clean, left, right,
                          start_cap, end_cap, raw[-1].time_ns)


def _contours(geometry):
    """按 TrueType 的绕向输出外轮廓（顺时针）和洞（逆时针）。"""
    if geometry is None or geometry.is_empty:
        return
    if geometry.geom_type == 'Polygon':
        polygon = orient(geometry, sign=-1.0)
        yield list(polygon.exterior.coords)
        for ring in polygon.interiors:
            yield list(ring.coords)
    elif geometry.geom_type in ('MultiPolygon', 'GeometryCollection'):
        for part in geometry.geoms:
            yield from _contours(part)


def _stroke_shapes(record: dict, weight: float, taper: bool, speed_ink: bool, tilt_ink: bool):
    for stroke in record.get('strokes') or []:
        geom = _stroke_geometry(stroke, weight, taper, speed_ink, tilt_ink)
        if geom is not None and not geom.shape.is_empty:
            yield geom


def _merge_shapes(shapes):
    merged = unary_union([shape.shape for shape in shapes])
    parts = list(merged.geoms) if merged.geom_type in ('MultiPolygon', 'GeometryCollection') else [merged]
    return [part for part in parts if part.geom_type == 'Polygon' and not part.is_empty]


def _glyph_polygons(record: dict, weight: float = 1.0, taper: bool = False,
                    speed_ink: bool = False, tilt_ink: bool = False):
    return _merge_shapes(_stroke_shapes(record, weight, taper, speed_ink, tilt_ink))


def _xy_int(pt):
    return tuple(int(round(v)) for v in pt)


def _integer_contours(geom):
    for ring in _contours(geom):
        pts = []
        for pt in map(_xy_int, ring):
            if not pts or pts[-1] != pt:
                pts.append(pt)
        if pts and pts[0] == pts[-1]:
            pts.pop()
        if len(set(pts)) >= 3:
            area = sum(x1*y2 - x2*y1 for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]))
            if area:
                yield pts


def _dynamic_glyph(shapes):
    if not shapes:
        return None
    previous_source_end = None
    previous_end = 0
    strokes = []
    for shape in shapes:
        contours = list(_integer_contours(shape.shape))
        if not contours:
            continue
        source_start = shape.samples[0].time_ns
        # Undo/restored strokes may have been recorded after a reboot. Maintain stored pen order.
        start_ns = stroke_start_ns(previous_source_end, previous_end, source_start)
        end_ns = start_ns + max(0, shape.end_ns - source_start)
        previous_end = end_ns
        previous_source_end = shape.end_ns

        def relative_ms(time_ns):
            return (start_ns + max(0, time_ns - source_start)) / 1_000_000

        strokes.append({
            'startMs': start_ns / 1_000_000,
            'endMs': end_ns / 1_000_000,
            'contours': contours,
            'samples': [(*_xy_int(p.xy), relative_ms(p.time_ns), round(p.radius, 4))
                        for p in shape.samples],
            'left': [_xy_int(p) for p in shape.left],
            'right': [_xy_int(p) for p in shape.right],
            'startCap': next(_integer_contours(shape.start_cap), []),
            'endCap': next(_integer_contours(shape.end_cap), []),
        })
    return {'durationMs': strokes[-1]['endMs'], 'strokes': strokes} if strokes else None


def _build_glyph_from_shapes(shapes):
    pen = TTGlyphPen(None)
    min_x = None
    polys = _merge_shapes(shapes)
    if polys:
        merged = polys[0] if len(polys) == 1 else MultiPolygon(polys)
        for pts in _integer_contours(merged):
            for x, _ in pts:
                min_x = x if min_x is None else min(min_x, x)
            pen.moveTo(pts[0])
            for pt in pts[1:]:
                pen.lineTo(pt)
            pen.closePath()
    return pen.glyph(), 0 if min_x is None else min_x


def build_glyph(record: dict, weight: float = 1.0, taper: bool = False,
                speed_ink: bool = False, tilt_ink: bool = False) -> tuple[object, int]:
    return _build_glyph_from_shapes(_stroke_shapes(record, weight, taper, speed_ink, tilt_ink))


def glyph_name(ch: str) -> str:
    return 'uni%04X' % ord(ch)


def build_font(glyphs: dict[str, dict], out_path: str, family: str, weight: float = 1.0,
               taper: bool = False, speed_ink: bool = False, tilt_ink: bool = False,
               *, dynamic: bool = False, author: str = 'Xiwei753', license_text: str = '',
               license_url: str = '') -> None:
    chars = sorted(ch for ch in glyphs if len(ch) == 1 and not 0xD800 <= ord(ch) <= 0xDFFF)
    if not chars:
        raise ValueError('没有可用的 Unicode 字符')
    order = ['.notdef'] + [glyph_name(ch) for ch in chars]
    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap({ord(ch): glyph_name(ch) for ch in chars})

    glyph_table = {'.notdef': TTGlyphPen(None).glyph()}
    metrics = {'.notdef': (UPM, 0)}
    timelines = {}
    for ch in chars:
        shapes = list(_stroke_shapes(glyphs[ch], weight, taper, speed_ink, tilt_ink))
        glyph, min_x = _build_glyph_from_shapes(shapes)
        if dynamic and (timeline := _dynamic_glyph(shapes)) is not None:
            timelines[ord(ch)] = timeline
        name = glyph_name(ch)
        glyph_table[name] = glyph
        metrics[name] = (UPM, min_x)

    fb.setupGlyf(glyph_table)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=880, descent=-220)
    names = {
        'familyName': family,
        'styleName': 'Regular',
        'uniqueFontIdentifier': family + ';1.0',
        'fullName': family,
        'psName': family.replace(' ', '') + '-Regular',
        'version': 'Version 1.000',
        'copyright': f'Copyright {author}',
        'designer': author,
    }
    if license_text:
        names['licenseDescription'] = license_text
    if license_url:
        names['licenseInfoURL'] = license_url
    fb.setupNameTable(names)
    fb.setupOS2(
        sTypoAscender=820,
        sTypoDescender=-180,
        sTypoLineGap=0,
        usWinAscent=900,
        usWinDescent=220,
        achVendID='SUJI',
        fsType=0,
    )
    fb.setupPost()
    if dynamic:
        add_table(fb.font, timelines)

    out = Path(out_path)
    out.parent.mkdir(parents=True, exist_ok=True)
    fb.save(str(out))


def render_preview(font_path: str, out_path: str, text: str) -> None:
    from PIL import Image, ImageDraw, ImageFont

    size = 96
    font = ImageFont.truetype(font_path, size)
    line_height = int(size * 1.5)
    width = 40 + int(font.getlength(text))
    image = Image.new('L', (max(width, 200), line_height + 60), 255)
    draw = ImageDraw.Draw(image)
    draw.text((20, 30), text, font=font, fill=0)
    Path(out_path).parent.mkdir(parents=True, exist_ok=True)
    image.save(out_path)


def write_svg(polys, ch: str, out_dir: str) -> str:
    """把一个字写成 SVG（1000 单位 em，字体坐标翻转成屏幕坐标）。"""
    d_parts = []
    for poly in polys:
        for ring in [poly.exterior] + list(poly.interiors):
            coords = list(ring.coords)
            if len(coords) < 4:
                continue
            d_parts.append('M ' + ' L '.join('%.1f %.1f' % (x, y) for x, y in coords) + ' Z')
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000">'
           '<g transform="translate(0,1000) scale(1,-1)">'
           '<path d="' + ' '.join(d_parts) + '" fill="#2F2A24" fill-rule="evenodd"/></g></svg>')
    Path(out_dir).mkdir(parents=True, exist_ok=True)
    path = Path(out_dir) / ('u%04X.svg' % ord(ch))
    path.write_text(svg, encoding='utf-8')
    return str(path)


def main() -> None:
    parser = argparse.ArgumentParser(description='素笺手作字形包 → TrueType 字体')
    parser.add_argument('--input', required=True, help='采集器导出的 zip 或解压目录（正式构建建议用仓库外私有目录）')
    parser.add_argument('--output', required=True, help='输出 .ttf 路径')
    parser.add_argument('--family', default='Sujian Hand', help='字体家族名')
    parser.add_argument('--preview', default='', help='可选：输出预览 PNG')
    parser.add_argument('--weight', type=float, default=1.0, help='整体笔粗倍率，例如 0.75 细 / 1.4 粗')
    parser.add_argument('--svg-dir', default='', help='可选：每个字额外输出一份 SVG 轨迹轮廓')
    parser.add_argument('--taper', action=argparse.BooleanOptionalAction, default=False, help='起笔/收笔收锋（实验，默认关）')
    parser.add_argument('--speed-ink', action=argparse.BooleanOptionalAction, default=False, help='快笔变细（实验，默认关）')
    parser.add_argument('--tilt-ink', action='store_true', help='按笔身倾角做侧锋（椭圆笔尖）')
    parser.add_argument('--dynamic', action='store_true', help='写入素笺动态笔迹 SJHW 表')
    parser.add_argument('--baseline', type=float, default=0.88, help='书写格基线位置（旧样本 0.78）')
    parser.add_argument('--author', default='Xiwei753', help='笔迹作者（默认 Xiwei753）')
    parser.add_argument('--license', default='', help='字体授权声明（可选，由作者填写）')
    parser.add_argument('--license-url', default='', help='字体授权链接（可选，由作者填写）')
    args = parser.parse_args()
    global BASELINE
    BASELINE = args.baseline

    glyphs = load_glyphs(args.input)
    if not glyphs:
        raise SystemExit('没有找到可用的字形（检查 zip 里是否有 .json）')
    build_font(glyphs, args.output, args.family, args.weight, args.taper,
               args.speed_ink, args.tilt_ink, dynamic=args.dynamic, author=args.author,
               license_text=args.license, license_url=args.license_url)
    print(f'字体已生成：{args.output}（{len(glyphs)} 个字形：{"".join(sorted(glyphs))}）')
    if args.svg_dir:
        count = 0
        for ch, record in glyphs.items():
            polys = _glyph_polygons(record, args.weight, args.taper,
                                     args.speed_ink, args.tilt_ink)
            if polys:
                write_svg(polys, ch, args.svg_dir)
                count += 1
        print(f'SVG 已生成：{args.svg_dir}（{count} 个）')
    if args.preview:
        text = ''.join(sorted(glyphs))
        render_preview(args.output, args.preview, text)
        print(f'预览已生成：{args.preview}')


if __name__ == '__main__':
    main()
