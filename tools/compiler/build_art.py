#!/usr/bin/env python3
"""Compile a drawing source JSON into the standalone .sjart exchange format.

Published output keeps only the canvas, processed strokes and relative time.
Use --keep-source only for private drafts or synthetic editing fixtures.
"""
from __future__ import annotations

import argparse
import json
import math
import re
from pathlib import Path
from xml.sax.saxutils import quoteattr

from ink_geometry import pressure_radius, stroke_start_ns

FORMAT = "sujian.handdrawn"
MAX_BYTES = 8 * 1024 * 1024
MAX_POINTS = 100_000
MAX_RESOURCES = 128
MAX_TIME_MS = 120_000
KINDS = {"icon", "decoration", "animation", "component"}
ID = re.compile(r"[a-z][a-z0-9]*(?:\.[a-z][a-z0-9]*)+")


def finite(value: object) -> float:
    if type(value) not in (int, float) or not math.isfinite(value):
        raise ValueError("expected a finite number")
    return float(value)


def compile_strokes(source: dict, animated: bool) -> tuple[dict, list[dict]]:
    """Map collector width-relative coordinates into a padded, uniform viewBox."""
    raw = source.get("refinedStrokes", source["strokes"])
    if not 0 < len(raw) <= MAX_POINTS:
        raise ValueError("expected at least one nonempty stroke")
    strokes = []
    previous_source_end = None
    previous_end = 0
    count = 0
    for stroke in raw:
        width = finite(stroke["width"])
        if not 0 < width <= 1:
            raise ValueError("expected a positive, width-relative pen width")
        points = stroke["points"]
        count += len(points)
        if not points or count > MAX_POINTS:
            raise ValueError("empty stroke or too many samples")
        # Historical events can be returned out of order; sort a copy, never the raw record.
        timestamp = lambda p: int(finite(p["t"]))
        points = sorted(points, key=timestamp)
        source_start = timestamp(points[0])
        start_ns = stroke_start_ns(previous_source_end, previous_end, source_start)
        samples = []
        for p in points:
            t = (start_ns + timestamp(p) - source_start) / 1_000_000 if animated else 0
            if t > MAX_TIME_MS:
                raise ValueError("timeline exceeds two minutes")
            samples.append([finite(p["x"]), finite(p["y"]), t,
                            pressure_radius(width, finite(p.get("pressure", 1)))])
        strokes.append({"points": samples})
        previous_source_end = timestamp(points[-1])
        previous_end = start_ns + previous_source_end - source_start

    points = [p for stroke in strokes for p in stroke["points"]]
    x1 = min(x - r for x, _, _, r in points)
    x2 = max(x + r for x, _, _, r in points)
    y1 = min(y - r for _, y, _, r in points)
    y2 = max(y + r for _, y, _, r in points)
    pad = max(x2 - x1, y2 - y1) * 0.06
    scale = 960 / (max(x2 - x1, y2 - y1) + 2 * pad)
    for p in points:
        p[0] = round((p[0] - x1 + pad) * scale, 6)
        p[1] = round((p[1] - y1 + pad) * scale, 6)
        p[2] = round(p[2], 6)
        p[3] = round(p[3] * scale, 6)
    canvas = {"width": round((x2 - x1 + 2 * pad) * scale, 6),
              "height": round((y2 - y1 + 2 * pad) * scale, 6)}
    return canvas, strokes


def compile_pack(source: dict, *, keep_source: bool = False) -> dict:
    """Build a published pack with rendering geometry and relative time only.

    ``keep_source`` embeds the editable raw stylus record for private drafts and
    synthetic round-trip fixtures. Published packs must leave it off so device
    metadata and absolute capture timestamps cannot leak.
    """
    items = source["resources"]
    if not 0 < len(items) <= MAX_RESOURCES:
        raise ValueError("expected 1–128 resources")
    name = source["name"]
    if not isinstance(name, str) or not name.strip():
        raise ValueError("missing package name")
    pack = {"format": FORMAT, "version": 1, "name": name, "resources": []}
    for key in ("author", "license"):
        if key in source:
            if not isinstance(source[key], str):
                raise ValueError(f"{key} must be text")
            pack[key] = source[key]
    ids = set()
    count = 0
    for item in items:
        rid = item["id"]
        if not isinstance(rid, str) or not ID.fullmatch(rid) or len(rid) > 128 or rid in ids:
            raise ValueError(f"invalid or duplicate resource ID: {rid!r}")
        ids.add(rid)
        kind = item["kind"]
        if kind not in KINDS or type(item["animated"]) is not bool:
            raise ValueError("unknown kind or invalid animated flag")
        color = item["color"]
        if color["role"] not in {"foreground", "accent", "fixed"}:
            raise ValueError("unknown color role")
        if color["role"] == "fixed":
            rgba = color.get("rgba")
            if (not isinstance(rgba, list) or len(rgba) != 4
                    or any(type(v) is not int or not 0 <= v <= 255 for v in rgba)):
                raise ValueError("fixed color requires four RGBA bytes")
        elif "rgba" in color:
            raise ValueError("theme colors must not supply fixed RGBA bytes")
        canvas, strokes = compile_strokes(item["source"], item["animated"])
        count += sum(len(s["points"]) for s in strokes)
        if count > MAX_POINTS:
            raise ValueError("too many samples across pack")
        resource = {k: item[k] for k in ("id", "kind", "color", "animated")}
        for key in ("author", "license"):
            value = item.get(key)
            if value is None and isinstance(item.get("source"), dict):
                value = item["source"].get(key)
            if value is not None:
                if not isinstance(value, str):
                    raise ValueError(f"{key} must be text")
                resource[key] = value
        if keep_source:
            resource["source"] = item["source"]
        resource.update(canvas=canvas, strokes=strokes)
        pack["resources"].append(resource)
    return pack


def encoded(pack: dict) -> bytes:
    data = (json.dumps(pack, ensure_ascii=False, allow_nan=False, separators=(",", ":")) + "\n").encode()
    if len(data) > MAX_BYTES:
        raise ValueError("package exceeds 8 MiB")
    return data


def svg(resource: dict) -> str:
    """SVG uses one compound nonzero path so same-color primitives do not blend twice."""
    width, height = resource["canvas"]["width"], resource["canvas"]["height"]
    parts: list[str] = []
    for stroke in resource["strokes"]:
        last = None
        for x, y, _, r in stroke["points"]:
            parts.append(f"M{x+r:g},{y:g} A{r:g},{r:g},0,1,1,{x-r:g},{y:g} "
                         f"A{r:g},{r:g},0,1,1,{x+r:g},{y:g} Z")
            if last:
                u, v, z = last
                length = math.hypot(x-u, y-v)
                if length:
                    nx, ny = -(y-v)/length, (x-u)/length
                    corners = [(u-z*nx, v-z*ny), (x-r*nx, y-r*ny),
                               (x+r*nx, y+r*ny), (u+z*nx, v+z*ny)]
                    parts.append("M" + " L".join(f"{a:g},{b:g}" for a, b in corners) + " Z")
            last = (x, y, r)
    color = resource["color"]
    fill = "currentColor"
    opacity = 1
    if color["role"] == "fixed":
        red, green, blue, alpha = color["rgba"]
        fill = f"#{red:02x}{green:02x}{blue:02x}"
        opacity = alpha/255
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {width:g} {height:g}">'
            f'<path fill={quoteattr(fill)} fill-opacity="{opacity:g}" fill-rule="nonzero" '
            f'd={quoteattr(" ".join(parts))}/></svg>\n')


def main() -> None:
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--input", required=True, type=Path, action="append")
    cli.add_argument("--name", help="package name when combining inputs")
    cli.add_argument("--output", required=True, type=Path)
    cli.add_argument("--svg-dir", type=Path)
    cli.add_argument("--keep-source", action="store_true",
                     help="保留可编辑原始笔迹（仅限私有草稿或合成联调，发布包不要使用）")
    args = cli.parse_args()
    try:
        merged = None
        for path in args.input:
            if path.stat().st_size > MAX_BYTES:
                raise ValueError("source exceeds 8 MiB")
            source = json.loads(path.read_text(encoding="utf-8"))
            if "format" in source and (source["format"], source.get("version")) != (FORMAT, 1):
                raise ValueError("unsupported input format or version")
            if merged is None:
                merged = {k: v for k, v in source.items() if k in ("name", "author", "license")}
                merged["resources"] = []
            resources = source["resources"]
            # Mixed inputs carry attribution per resource; published packs omit the raw source.
            if len(args.input) > 1:
                for item in resources:
                    for key in ("author", "license"):
                        if key in source and key not in item:
                            item[key] = source[key]
            merged["resources"].extend(resources)
        if args.name:
            merged["name"] = args.name
        if len(args.input) > 1:
            # Mixed authors or licenses are attributed per resource, not to the entire pack.
            merged.pop("author", None)
            merged.pop("license", None)
        pack = compile_pack(merged, keep_source=args.keep_source)
        args.output.write_bytes(encoded(pack))
        if args.svg_dir is not None:
            args.svg_dir.mkdir(parents=True, exist_ok=True)
            for resource in pack["resources"]:
                (args.svg_dir / (resource["id"] + ".svg")).write_text(svg(resource), encoding="utf-8")
    except (OSError, ValueError, OverflowError, KeyError, TypeError) as exc:
        cli.error(str(exc))


if __name__ == "__main__":
    main()
