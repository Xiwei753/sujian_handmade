"""Build and read the SJHW v1 OpenType extension (see SJHW.md)."""

from __future__ import annotations

import json
from pathlib import Path
from struct import Struct

from fontTools.ttLib import TTFont, newTable

TAG = 'SJHW'
VERSION = (1, 0)
HEADER = Struct('>HHI')
ENTRY = Struct('>III')

# Published fonts carry rendering geometry and relative time only.
GLYPH_FIELDS = frozenset({'durationMs', 'strokes'})
STROKE_FIELDS = frozenset({
    'startMs', 'endMs', 'contours', 'samples', 'left', 'right', 'startCap', 'endCap',
})


def _validate_public_glyph(codepoint: int, glyph: dict) -> None:
    if not isinstance(glyph, dict):
        raise ValueError(f'U+{codepoint:04X} 的 SJHW 记录不是对象')
    missing = GLYPH_FIELDS - set(glyph)
    if missing:
        raise ValueError(f'U+{codepoint:04X} 的 SJHW 记录缺少字段：{sorted(missing)}')
    extra = set(glyph) - GLYPH_FIELDS
    if extra:
        raise ValueError(f'U+{codepoint:04X} 的 SJHW 记录含非发布字段：{sorted(extra)}')
    duration = glyph['durationMs']
    if not isinstance(duration, (int, float)) or not 0 <= duration:
        raise ValueError(f'U+{codepoint:04X} 的 durationMs 无效')
    if not isinstance(glyph['strokes'], list):
        raise ValueError(f'U+{codepoint:04X} 的 strokes 不是数组')
    for stroke in glyph['strokes']:
        if not isinstance(stroke, dict):
            raise ValueError(f'U+{codepoint:04X} 的笔画不是对象')
        missing = STROKE_FIELDS - set(stroke)
        if missing:
            raise ValueError(f'U+{codepoint:04X} 的笔画缺少字段：{sorted(missing)}')
        extra = set(stroke) - STROKE_FIELDS
        if extra:
            raise ValueError(f'U+{codepoint:04X} 的笔画含非发布字段：{sorted(extra)}')
        start, end = stroke['startMs'], stroke['endMs']
        if not 0 <= start <= end <= duration + 1e-6:
            raise ValueError(f'U+{codepoint:04X} 的时间轴不是相对毫秒')
        samples = stroke.get('samples') or []
        if not samples:
            raise ValueError(f'U+{codepoint:04X} 的笔画没有采样点')
        previous = start
        for sample in samples:
            if len(sample) != 4:
                raise ValueError(f'U+{codepoint:04X} 的采样点不是 [x,y,t,r]')
            t = sample[2]
            if not previous <= t <= end + 1e-6:
                raise ValueError(f'U+{codepoint:04X} 的采样时间不在相对时间轴内')
            previous = t


def add_table(font: TTFont, glyphs: dict[int, dict]) -> None:
    for codepoint, glyph in glyphs.items():
        _validate_public_glyph(codepoint, glyph)
    contents = bytearray(HEADER.pack(*VERSION, len(glyphs)))
    payload = bytearray()
    payload_base = HEADER.size + ENTRY.size * len(glyphs)
    for codepoint, glyph in sorted(glyphs.items()):
        data = json.dumps(glyph, separators=(',', ':'), allow_nan=False).encode('utf-8')
        contents.extend(ENTRY.pack(codepoint, payload_base + len(payload), len(data)))
        payload.extend(data)
    table = newTable(TAG)
    table.data = bytes(contents + payload)
    font[TAG] = table


def read_glyph(path: str | Path, ch: str) -> tuple[int, dict]:
    """Return unitsPerEm and the requested glyph; do not decode other glyphs."""
    codepoint = ord(ch)
    with TTFont(path, lazy=True) as font:
        if TAG not in font:
            raise ValueError('字体没有 SJHW 笔迹表')
        data = font.getTableData(TAG)
        if len(data) < HEADER.size:
            raise ValueError('SJHW 表头不完整')
        major, minor, count = HEADER.unpack_from(data)
        if (major, minor) != VERSION:
            raise ValueError(f'不支持的 SJHW 版本：{major}.{minor}')
        payload_base = HEADER.size + count * ENTRY.size
        if payload_base > len(data):
            raise ValueError('SJHW 索引不完整')

        low, high = 0, count
        while low < high:
            mid = (low + high) // 2
            cp, offset, length = ENTRY.unpack_from(data, HEADER.size + mid * ENTRY.size)
            if cp < codepoint:
                low = mid + 1
            elif cp > codepoint:
                high = mid
            else:
                if not length or not payload_base <= offset <= len(data) - length:
                    raise ValueError('SJHW 字形数据越界')
                return font['head'].unitsPerEm, json.loads(data[offset:offset + length])
    raise ValueError(f'字体没有 U+{codepoint:04X} 的动态笔迹')
