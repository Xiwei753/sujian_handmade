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


def add_table(font: TTFont, glyphs: dict[int, dict]) -> None:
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
