import tempfile
import unittest
from pathlib import Path

from PIL import Image

from atlas_generator import AtlasOptions, generate_atlas, inspect_atlas, parse_entries
from src.atlas.generator import _mip_chain, _parse_text_color, _premultiply_alpha


FONT = Path(__file__).resolve().parents[1] / "fonts" / "NotoSansKR-Variable.ttf"
BLANK = {"id": "", "text": ""}


class AtlasDiagnosticsTests(unittest.TestCase):
    def test_premultiplied_mips_keep_rgb_within_alpha(self):
        # Sparse coverage produces a rounding overshoot at the second reduction.
        source = Image.new("RGBA", (8, 1), (120, 204, 170, 255))
        source.putalpha(Image.frombytes("L", source.size, bytes([0, 0, 38, 0, 0, 0, 101, 196])))
        levels = _mip_chain(_premultiply_alpha(source), premultiplied=True)
        self.assertEqual([level.width for level in levels], [8, 4, 2, 1])
        alpha = source.getchannel("A")
        for level in levels:
            alpha = alpha.resize(level.size, Image.Resampling.LANCZOS)
            self.assertEqual(level.getchannel("A").tobytes(), alpha.tobytes())
            for r, g, b, a in level.getdata():
                self.assertLessEqual(max(r, g, b), a)

    def test_color_validation_is_identical_for_inspection_and_export(self):
        self.assertEqual(_parse_text_color("#AbC123"), (171, 193, 35, 255))
        self.assertEqual(_parse_text_color("#00FF0000"), (0, 255, 0, 0))
        with tempfile.TemporaryDirectory() as temp:
            for value in ("red", "#abc", "#abcd", "#123456\n", "#1234567", "#gggggg"):
                with self.subTest(value=value):
                    options = AtlasOptions(FONT, text_color=value)
                    report = inspect_atlas("menu=Start", options)
                    self.assertEqual(report["diagnostics"][0]["field"], "text_color")
                    with self.assertRaisesRegex(ValueError, "#RRGGBB"):
                        generate_atlas([("menu", "Start")], Path(temp), options)
            self.assertEqual(list(Path(temp).iterdir()), [])

    def test_invalid_ids_are_data_not_txt_syntax(self):
        for key in ("#temp", "menu=start", " menu ", "a\nb", "NUL", ""):
            with self.subTest(key=key):
                rows = [{"id": "ok", "text": "ok"}, BLANK, {"id": key, "text": "test"}]
                result = inspect_atlas(rows, AtlasOptions(FONT))
                self.assertEqual(result["diagnostics"][0]["row"], 3)
                self.assertEqual(result["diagnostics"][0]["field"], "id")
                self.assertTrue(result["errors"])
                with self.assertRaisesRegex(ValueError, "3행"):
                    parse_entries(rows)

    def test_blank_rows_and_duplicate_references(self):
        rows = [BLANK, {"id": "Menu", "text": "A"}, BLANK, {"id": "menu", "text": "B"}]
        report = inspect_atlas(rows, AtlasOptions(FONT))
        self.assertEqual(report["diagnostics"][0]["row"], 4)
        self.assertIn("2행", report["diagnostics"][0]["message"])
        self.assertEqual(parse_entries(rows[:3]), [("Menu", "A")])
        for invalid in ([], [BLANK], [{"id": "x"}], [None]):
            with self.assertRaises(ValueError):
                parse_entries(invalid)

    def test_legacy_comments_and_multiline_round_trip(self):
        source = "# comment\n\n entry = a=b\\nsecond "
        rows = [BLANK, BLANK, {"id": "entry", "text": "a=b\r\nsecond"}]
        self.assertEqual(parse_entries(source), [("entry", "a=b\nsecond")])
        self.assertEqual(parse_entries(source), parse_entries(rows))
        self.assertEqual(inspect_atlas(source, AtlasOptions(FONT)), inspect_atlas(rows, AtlasOptions(FONT)))

    def test_size_and_settings_diagnostics_have_separate_targets(self):
        rows = [BLANK, {"id": "wide", "text": "long text"}]
        options = AtlasOptions(FONT, sprite_size_mode="fixed", sprite_width=1, color_bleed=8)
        report = inspect_atlas(rows, options)
        self.assertEqual([(d["field"], d["row"]) for d in report["diagnostics"]],
                         [("color_bleed", None), ("sprite_width", 2)])
        self.assertIn("2행", report["errors"][1])


if __name__ == "__main__":
    unittest.main()
