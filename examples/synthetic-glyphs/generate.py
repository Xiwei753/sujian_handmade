#!/usr/bin/env python3
"""Generate the public synthetic glyph fixtures.

Every coordinate, pressure, tilt and timestamp below is produced from simple
parametric geometry. No author capture, sample, shift or copy is used.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

OUT = Path(__file__).resolve().parent


def point(x: float, y: float, t_ms: float, pressure: float, speed: float,
          tilt_x: float = 12.0, tilt_y: float = -4.0) -> dict:
    return {
        'x': round(x, 6),
        'y': round(y, 6),
        'pressure': round(pressure, 4),
        'tiltX': tilt_x,
        'tiltY': tilt_y,
        'roll': 0.0,
        'speed': round(speed, 6),
        't': int(round(t_ms * 1_000_000)),
    }


def stroke(width: float, points: list[dict]) -> dict:
    return {'width': width, 'penType': 'stylus', 'points': points}


def ellipse(center_x: float, center_y: float, rx: float, ry: float,
            steps: int, start_ms: float, end_ms: float) -> dict:
    duration = (end_ms - start_ms) / 1000
    speed = 2 * math.pi * math.sqrt((rx * rx + ry * ry) / 2) / duration if duration else 0.0
    points = []
    for i in range(steps):
        angle = 2 * math.pi * i / steps
        progress = i / (steps - 1)
        points.append(point(
            center_x + rx * math.sin(angle),
            center_y - ry * math.cos(angle),
            start_ms + (end_ms - start_ms) * progress,
            0.45 + 0.4 * math.sin(angle) ** 2,
            speed,
        ))
    return stroke(0.07, points)


def line(x1: float, y1: float, x2: float, y2: float, steps: int,
         start_ms: float, end_ms: float, width: float) -> dict:
    duration = (end_ms - start_ms) / 1000
    speed = math.hypot(x2 - x1, y2 - y1) / duration if duration else 0.0
    points = []
    for i in range(steps):
        progress = i / (steps - 1)
        points.append(point(
            x1 + (x2 - x1) * progress,
            y1 + (y2 - y1) * progress,
            start_ms + (end_ms - start_ms) * progress,
            0.55 + 0.35 * math.sin(math.pi * progress),
            speed,
        ))
    return stroke(width, points)


def main() -> None:
    # "0": one closed ellipse, 25 samples over 720 ms.
    zero = {'ch': '0', 'strokes': [ellipse(0.5, 0.5, 0.22, 0.30, 25, 0, 720)]}

    # "1": a short flag plus a vertical stem, with an explicit pen-up gap.
    one = {
        'ch': '1',
        'strokes': [
            line(0.36, 0.29, 0.50, 0.20, 6, 0, 100, 0.05),
            line(0.50, 0.20, 0.50, 0.78, 16, 180, 720, 0.07),
        ],
    }

    for record in (zero, one):
        path = OUT / ('u%04X.json' % ord(record['ch']))
        path.write_text(json.dumps(record, ensure_ascii=False, indent=2) + '\n',
                        encoding='utf-8')
        print(path.name)


if __name__ == '__main__':
    main()
