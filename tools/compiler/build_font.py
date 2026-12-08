#!/usr/bin/env python3
"""素笺手作 · 字形包 → TrueType 字体

读取平板采集器导出的 zip（或解压后的目录），把每笔的「中心线 + 笔宽」扩成轮廓，
再组装成 .ttf。基线、x 高度等参数和采集器里的辅助线保持一致。

用法：
    python3 build_font.py --input glyphs.zip --output out/SujianHand-Regular.ttf
    python3 build_font.py --input glyphs.zip --output out/x.ttf --preview out/preview.png
"""

from __future__ import annotations

import argparse
import json
import math
import zipfile
from pathlib import Path

from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen
from shapely.geometry import MultiPolygon, Point, Polygon
from shapely.geometry.polygon import orient
from shapely.ops import unary_union

UPM = 1000
# 采集器书写格里的基线位置（纵向 0 在格子顶部、1 在底部）
BASELINE = 0.78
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
    if not ch or not strokes:
        return {}
    return {ch: normalize_record(record)}


def _to_font_xy(x: float, y: float) -> tuple[float, float]:
    return x * UPM, (BASELINE - y) * UPM


def _stroke_geometry(stroke: dict, weight: float = 1.0, taper: bool = False,
                     speed_ink: bool = False, tilt_ink: bool = False):
    """一笔 → 带压力/速度/倾角变宽的缓冲区多边形（圆头）。"""
    points = stroke.get('points') or []
    width = float(stroke.get('width') or 0.0) * weight
    if width <= 0.0006 or not points:
        return None

    raw = []
    for p in points:
        press = p.get('pressure', 1.0)
        press = float(press) if isinstance(press, (int, float)) else 1.0
        press = min(max(press, 0.0), 1.0)
        r = max(width * (0.4 + 0.6 * press) * UPM / 2.0, 0.35)
        speed = p.get('speed', 0.0)
        speed = float(speed) if isinstance(speed, (int, float)) else 0.0
        tilt_x = p.get('tiltX', 0.0)
        tilt_y = p.get('tiltY', 0.0)
        tilt_x = float(tilt_x) if isinstance(tilt_x, (int, float)) else 0.0
        tilt_y = float(tilt_y) if isinstance(tilt_y, (int, float)) else 0.0
        if speed_ink and speed > 0:
            # 快笔收细：速度到 6 格宽/秒时只剩 60%
            r *= max(0.6, 1.0 - 0.4 * min(speed, 6.0) / 6.0)
        raw.append((_to_font_xy(float(p['x']), float(p['y'])), r, speed, tilt_x, tilt_y))

    clean = []
    for item in raw:
        if not clean or math.dist(item[0], clean[-1][0]) > 0.6:
            clean.append(item)
    if not clean:
        return None
    if len(clean) == 1:
        return Point(clean[0][0]).buffer(clean[0][1], quad_segs=16)

    n = len(clean)
    if n >= 5:
        # 平滑中心线与半径：去掉采样噪声，避免大字号下轮廓发毛
        win = 2
        smoothed = []
        for i in range(n):
            a = max(0, i - win)
            b = min(n, i + win + 1)
            cnt = b - a
            sx = sum(clean[j][0][0] for j in range(a, b)) / cnt
            sy = sum(clean[j][0][1] for j in range(a, b)) / cnt
            sr = sum(clean[j][1] for j in range(a, b)) / cnt
            smoothed.append(((sx, sy), sr, clean[i][2], clean[i][3], clean[i][4]))
        clean = smoothed

    if taper and n >= 3:
        # 起笔/收笔收锋：两端半径压到 45%，中间 12% 长度内恢复
        dists = [0.0]
        for i in range(1, n):
            dists.append(dists[-1] + math.dist(clean[i][0], clean[i - 1][0]))
        total = dists[-1] or 1.0
        for i in range(n):
            edge = min(dists[i], total - dists[i]) / total
            if edge < 0.12:
                clean[i] = (clean[i][0], clean[i][1] * (0.45 + 0.55 * edge / 0.12),
                            clean[i][2], clean[i][3], clean[i][4])

    # 侧锋：笔身倾斜时，笔尖接触面是椭圆，法线方向的有效半径随方向变化
    tilt_u = None
    tilt_s = 0.0
    if tilt_ink and n >= 2:
        ux = 0.0
        uy = 0.0
        for item in clean:
            ux += math.sin(math.radians(item[3]))
            uy += math.sin(math.radians(item[4]))
        mag = math.hypot(ux / n, uy / n)
        if mag > 0.05:
            tilt_u = (ux / n / mag, uy / n / mag)
            tilt_s = min(1.0, mag)

    left = []
    right = []
    for i in range(n):
        x, y = clean[i][0]
        r = clean[i][1]
        if i == 0:
            dx = clean[1][0][0] - x
            dy = clean[1][0][1] - y
        elif i == n - 1:
            dx = x - clean[-2][0][0]
            dy = y - clean[-2][0][1]
        else:
            dx = clean[i + 1][0][0] - clean[i - 1][0][0]
            dy = clean[i + 1][0][1] - clean[i - 1][0][1]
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
    return unary_union([band,
                        Point(clean[0][0]).buffer(clean[0][1], quad_segs=16),
                        Point(clean[-1][0]).buffer(clean[-1][1], quad_segs=16)])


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


def _glyph_polygons(record: dict, weight: float = 1.0, taper: bool = False,
                    speed_ink: bool = False, tilt_ink: bool = False):
    """一个字的所有笔画合并后的多边形（外轮廓 + 洞）。"""
    shapes = []
    for stroke in record.get('strokes') or []:
        geom = _stroke_geometry(stroke, weight, taper, speed_ink, tilt_ink)
        if geom is not None and not geom.is_empty:
            shapes.append(geom)
    if not shapes:
        return None
    merged = unary_union(shapes)
    parts = list(merged.geoms) if merged.geom_type in ('MultiPolygon', 'GeometryCollection') else [merged]
    polys = [part for part in parts if part.geom_type == 'Polygon' and not part.is_empty]
    return polys or None


def build_glyph(record: dict, weight: float = 1.0, taper: bool = False,
                speed_ink: bool = False, tilt_ink: bool = False) -> tuple[object, int]:
    pen = TTGlyphPen(None)
    min_x = None
    polys = _glyph_polygons(record, weight, taper, speed_ink, tilt_ink)
    if polys:
        merged = polys[0] if len(polys) == 1 else MultiPolygon(polys)
        for ring in _contours(merged):
            if len(ring) < 3:
                continue
            pts = [(int(round(x)), int(round(y))) for x, y in ring]
            if pts[0] == pts[-1]:
                pts = pts[:-1]
            if len(pts) < 3:
                continue
            for x, _ in pts:
                min_x = x if min_x is None else min(min_x, x)
            pen.moveTo(pts[0])
            for pt in pts[1:]:
                pen.lineTo(pt)
            pen.closePath()
    return pen.glyph(), 0 if min_x is None else min_x


def glyph_name(ch: str) -> str:
    return 'uni%04X' % ord(ch)


def build_font(glyphs: dict[str, dict], out_path: str, family: str, weight: float = 1.0,
               taper: bool = False, speed_ink: bool = False, tilt_ink: bool = False) -> None:
    chars = sorted(glyphs)
    order = ['.notdef'] + [glyph_name(ch) for ch in chars]
    fb = FontBuilder(UPM, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap({ord(ch): glyph_name(ch) for ch in chars})

    glyph_table = {'.notdef': TTGlyphPen(None).glyph()}
    metrics = {'.notdef': (UPM, 0)}
    for ch in chars:
        glyph, min_x = build_glyph(glyphs[ch], weight, taper, speed_ink, tilt_ink)
        name = glyph_name(ch)
        glyph_table[name] = glyph
        metrics[name] = (UPM, min_x)

    fb.setupGlyf(glyph_table)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=880, descent=-220)
    fb.setupNameTable({
        'familyName': family,
        'styleName': 'Regular',
        'uniqueFontIdentifier': family + ';1.0',
        'fullName': family,
        'psName': family.replace(' ', '') + '-Regular',
        'version': 'Version 1.000',
    })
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
    parser.add_argument('--input', required=True, help='采集器导出的 zip 或解压目录')
    parser.add_argument('--output', required=True, help='输出 .ttf 路径')
    parser.add_argument('--family', default='Sujian Hand', help='字体家族名')
    parser.add_argument('--preview', default='', help='可选：输出预览 PNG')
    parser.add_argument('--weight', type=float, default=1.0, help='整体笔粗倍率，例如 0.75 细 / 1.4 粗')
    parser.add_argument('--svg-dir', default='', help='可选：每个字额外输出一份 SVG 轨迹轮廓')
    parser.add_argument('--taper', action=argparse.BooleanOptionalAction, default=False, help='起笔/收笔收锋（实验，默认关）')
    parser.add_argument('--speed-ink', action=argparse.BooleanOptionalAction, default=False, help='快笔变细（实验，默认关）')
    parser.add_argument('--tilt-ink', action='store_true', help='按笔身倾角做侧锋（椭圆笔尖）')
    args = parser.parse_args()

    glyphs = load_glyphs(args.input)
    if not glyphs:
        raise SystemExit('没有找到可用的字形（检查 zip 里是否有 .json）')
    build_font(glyphs, args.output, args.family, args.weight, args.taper,
               args.speed_ink, args.tilt_ink)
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
