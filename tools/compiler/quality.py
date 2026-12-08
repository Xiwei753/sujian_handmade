#!/usr/bin/env python3
"""素笺手作 · 书写质量检查

读取采集器导出的字形数据，检查抖动、速度突变、重复描、笔画过短等问题，
给出「建议重写」清单。字体生成前先跑一遍，省得写完 8000 字才发现问题。

用法：
    python3 quality.py --input glyphs.zip
    python3 quality.py --input u0030.json --verbose
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from build_font import load_glyphs, normalize_record  # noqa: E402

JITTER_WARN = 8.0      # 平均每点转角超过 8° 判为抖动
SPEED_WARN = 10.0      # 速度峰值 / 中位数超过 10 判为速度突变
RETRACE_BOX = 0.55     # 两笔包围盒重叠超过 55%
RETRACE_DIST = 0.045   # 两笔中心线平均距离小于 0.045 格宽，判为重复描


def _pts(stroke: dict):
    out = []
    for p in stroke.get('points') or []:
        out.append((float(p['x']), float(p['y']), float(p.get('t', 0)),
                    float(p.get('pressure', 1.0)),
                    float(p.get('speed', 0.0)) if isinstance(p.get('speed'), (int, float)) else 0.0))
    return out


def _wrap(deg: float) -> float:
    while deg > 180:
        deg -= 360
    while deg < -180:
        deg += 360
    return deg


def jitter_of(points) -> float:
    if len(points) < 5:
        return 0.0
    # 先做 5 点平滑，避免坐标量化噪声把抖动算大
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    k = 2
    sx = []
    sy = []
    for i in range(len(xs)):
        a = max(0, i - k)
        b = min(len(xs), i + k + 1)
        sx.append(sum(xs[a:b]) / (b - a))
        sy.append(sum(ys[a:b]) / (b - a))
    turns = []
    dirs = []
    for i in range(1, len(sx)):
        dx = sx[i] - sx[i - 1]
        dy = sy[i] - sy[i - 1]
        if math.hypot(dx, dy) > 1e-6:
            dirs.append(math.degrees(math.atan2(dy, dx)))
    for i in range(1, len(dirs)):
        turns.append(abs(_wrap(dirs[i] - dirs[i - 1])))
    return sum(turns) / len(turns) if turns else 0.0


def speed_spike(points) -> float:
    speeds = [p[4] for p in points if p[4] > 0]
    if not speeds:
        # 老数据没有 speed，用时间戳现算
        speeds = []
        for i in range(1, len(points)):
            dt = points[i][2] - points[i - 1][2]
            if dt > 0:
                d = math.dist(points[i][:2], points[i - 1][:2])
                speeds.append(d * 1e9 / dt)
    if not speeds:
        return 0.0
    speeds.sort()
    median = speeds[len(speeds) // 2] or 1e-6
    return speeds[-1] / median


def bbox(points):
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    return min(xs), min(ys), max(xs), max(ys)


def box_iou(a, b) -> float:
    ix = max(0.0, min(a[2], b[2]) - max(a[0], b[0]))
    iy = max(0.0, min(a[3], b[3]) - max(a[1], b[1]))
    inter = ix * iy
    area_a = max(1e-9, (a[2] - a[0]) * (a[3] - a[1]))
    area_b = max(1e-9, (b[2] - b[0]) * (b[3] - b[1]))
    return inter / (area_a + area_b - inter)


def resample(points, n: int = 20):
    if len(points) <= n:
        return [p[:2] for p in points]
    step = (len(points) - 1) / (n - 1)
    return [points[min(len(points) - 1, int(round(i * step)))][:2] for i in range(n)]


def retraces(strokes) -> int:
    count = 0
    pts = [_pts(s) for s in strokes]
    for i in range(len(pts)):
        for j in range(i + 1, len(pts)):
            if not pts[i] or not pts[j]:
                continue
            if box_iou(bbox(pts[i]), bbox(pts[j])) < RETRACE_BOX:
                continue
            a = resample(pts[i])
            b = resample(pts[j])
            dist = sum(math.dist(a[k], b[k]) for k in range(min(len(a), len(b)))) / min(len(a), len(b))
            if dist < RETRACE_DIST:
                count += 1
    return count


def check_record(record: dict) -> dict:
    strokes = record.get('strokes') or []
    all_pts = []
    for s in strokes:
        all_pts.extend(_pts(s))
    if not all_pts:
        return {'points': 0, 'strokes': 0, 'duration': 0.0, 'jitter': 0.0,
                'spike': 0.0, 'retrace': 0, 'issues': ['空字形']}
    t0 = min(p[2] for p in all_pts)
    t1 = max(p[2] for p in all_pts)
    jitter = max((jitter_of(_pts(s)) for s in strokes), default=0.0)
    spike = max((speed_spike(_pts(s)) for s in strokes), default=0.0)
    retrace = retraces(strokes)
    issues = []
    if jitter > JITTER_WARN:
        issues.append('抖动')
    if spike > SPEED_WARN:
        issues.append('速度突变')
    if retrace > 0:
        issues.append('重复描')
    if len(strokes) == 0:
        issues.append('没有笔画')
    for s in strokes:
        if 0 < len(s.get('points') or []) < 6:
            issues.append('笔画过短')
            break
    return {'points': len(all_pts), 'strokes': len(strokes),
            'duration': (t1 - t0) / 1e9, 'jitter': jitter, 'spike': spike,
            'retrace': retrace, 'issues': issues}


def main() -> None:
    parser = argparse.ArgumentParser(description='字形数据质量检查')
    parser.add_argument('--input', required=True, help='zip / 目录 / 单个 json')
    parser.add_argument('--verbose', action='store_true', help='输出每个问题的细节')
    args = parser.parse_args()

    path = Path(args.input)
    if path.is_file() and path.suffix == '.json':
        records = {path.stem: normalize_record(json.loads(path.read_text(encoding='utf-8')))}
    else:
        records = load_glyphs(str(path))

    if not records:
        raise SystemExit('没有找到字形数据')

    print('%-4s %4s %5s %7s %6s %6s %5s  %s' % ('字', '笔画', '点数', '时长s', '抖动°', '速度峰', '重描', '结论'))
    bad = []
    for ch in sorted(records):
        r = check_record(records[ch])
        issues = r['issues']
        if issues:
            bad.append(ch)
        note = ' / '.join(issues) if issues else '正常'
        print('%-4s %4d %5d %7.2f %6.1f %6.1f %5d  %s' %
              (ch, r['strokes'], r['points'], r['duration'], r['jitter'], r['spike'], r['retrace'], note))
        if args.verbose and issues:
            print('      建议重写「%s」：%s' % (ch, '，'.join(issues)))

    print()
    if bad:
        print('建议重写：%s（共 %d 个）' % (' '.join(bad), len(bad)))
    else:
        print('全部通过，可以生成字体。')


if __name__ == '__main__':
    main()
