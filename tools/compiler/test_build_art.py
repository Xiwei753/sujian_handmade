from __future__ import annotations

import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET

from build_art import compile_pack, encoded, svg

ROOT = Path(__file__).resolve().parents[2]
SAMPLE = ROOT / "examples/handdrawn-v1"


class ArtExportTests(unittest.TestCase):
    def source(self):
        return json.loads((SAMPLE / "paired-source.json").read_text())

    def test_paired_fixture_and_raw_ink(self):
        source = self.source()
        pack = compile_pack(source, keep_source=True)
        self.assertEqual(encoded(pack), (SAMPLE / "paired.sjart").read_bytes())
        animated, static = pack["resources"]
        self.assertEqual(animated["source"], source["resources"][0]["source"])
        self.assertEqual([len(s["points"]) for s in animated["strokes"]], [17, 3, 1])
        self.assertEqual(animated["strokes"][1]["points"][0][2], 580)
        self.assertEqual(animated["strokes"][2]["points"][0][2], 1030)
        self.assertNotEqual(animated["canvas"]["width"], animated["canvas"]["height"])
        self.assertFalse(static["animated"])
        self.assertTrue(all(p[2] == 0 for s in static["strokes"] for p in s["points"]))
        for item in pack["resources"]:
            for stroke in item["strokes"]:
                for x, y, _, r in stroke["points"]:
                    self.assertGreater(r, 0)
                    self.assertGreater(x - r, 0)
                    self.assertGreater(y - r, 0)
                    self.assertLess(x + r, item["canvas"]["width"])
                    self.assertLess(y + r, item["canvas"]["height"])

    def test_published_pack_omits_private_source(self):
        source = self.source()
        item = source["resources"][0]
        item["source"]["author"] = "Synthetic fixture"
        item["source"]["license"] = "CC0-1.0"
        resource = compile_pack(source)["resources"][0]
        self.assertNotIn("source", resource)
        self.assertEqual(resource["author"], "Synthetic fixture")
        self.assertEqual(resource["license"], "CC0-1.0")
        self.assertNotIn('"source"', encoded(compile_pack(source)).decode())

    def test_clock_reset_is_monotonic(self):
        source = self.source()
        item = source["resources"][0]["source"]
        for point in item["strokes"][1]["points"]:
            point["t"] -= 650_000_000
        resource = compile_pack(source)["resources"][0]
        self.assertEqual(resource["strokes"][1]["points"][0][2],
                         resource["strokes"][0]["points"][-1][2])

    def test_resolution_and_svg_match_ink(self):
        source = self.source()
        source["resources"][0]["source"]["refinedStrokes"] = source["resources"][0]["source"]["strokes"][2:]
        item = compile_pack(source)["resources"][0]
        self.assertEqual(len(item["strokes"]), 1)
        self.assertEqual(len(source["resources"][0]["source"]["strokes"]), 3)
        self.assertNotIn("source", item)
        self.assertEqual(item["canvas"]["width"], item["canvas"]["height"])
        path = list(ET.fromstring(svg(item)))[0]
        self.assertEqual(path.attrib["fill"], "currentColor")
        self.assertEqual(path.attrib["fill-rule"], "nonzero")
        self.assertEqual(path.attrib["d"].count("A"), 2)

    def test_wrong_id_color_and_timeline_rejected(self):
        for change in (lambda r: r[0].pop("id"),
                       lambda r: r[0].update(id=r[1]["id"]),
                       lambda r: r[0].update(color={"role": "fixed", "rgba": [0, 0, 0, 300]}),
                       lambda r: r[0].update(color={"role": "foreground", "rgba": [0, 0, 0, 255]}),
                       lambda r: r[0]["source"]["strokes"][-1]["points"][-1].update(t=130_000_000_000)):
            source = self.source()
            change(source["resources"])
            with self.assertRaises((KeyError, ValueError)):
                compile_pack(source)

    def test_cli_batch_and_svg(self):
        source = self.source()
        with tempfile.TemporaryDirectory() as directory:
            temp = Path(directory)
            paths = []
            for item in source["resources"]:
                path = temp / (item["id"] + ".json")
                path.write_text(json.dumps(source | {"resources": [item]}))
                paths.extend(("--input", str(path)))
            output = temp / "paired.sjart"
            svgs = temp / "svg"
            subprocess.run([sys.executable, str(ROOT / "tools/compiler/build_art.py"),
                            *paths, "--name", "Batch", "--output", str(output),
                            "--svg-dir", str(svgs)], check=True)
            combined = json.loads(output.read_text())
            self.assertEqual(combined["name"], "Batch")
            self.assertNotIn("license", combined)
            self.assertEqual([r["id"] for r in combined["resources"]], ["icon.search", "icon.add"])
            self.assertNotIn("source", combined["resources"][0])
            self.assertEqual(combined["resources"][0]["license"], "CC0-1.0")
            self.assertEqual(sorted(p.name for p in svgs.iterdir()), ["icon.add.svg", "icon.search.svg"])


if __name__ == "__main__":
    unittest.main()
