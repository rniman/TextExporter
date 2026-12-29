"""Optional Windows integration tests. Build atlas_dx12.exe first, then run
python -m unittest -v tests.dx12_integration from the repository root.
"""
import json
import subprocess
import tempfile
import unittest
from pathlib import Path

from PIL import Image, ImageStat

from atlas_generator import AtlasOptions, generate_atlas


ROOT = Path(__file__).resolve().parents[1]
EXE = ROOT / "build" / "dx12" / "atlas_dx12.exe"
EXAMPLE = ROOT / "output" / "example" / "atlas.json"


class Dx12SampleTests(unittest.TestCase):
    def export(self, mode="straight", scale=1):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        options = AtlasOptions(
            ROOT / "fonts" / "NotoSansKR-Variable.ttf", font_size=20,
            atlas_width=256, max_atlas_height=128, padding=4, trim_width=True,
            layout_mode="centered_rows", sprite_size_mode="fixed",
            sprite_width=84, sprite_height=40, generate_mipmaps=True,
            text_color="#78CCAA92", alpha_mode=mode, render_scale=scale,
        )
        entries = [("one", "One"), ("two", "Two"), ("three", "세 번째")]
        return generate_atlas(entries, Path(tmp.name) / "한글 테스트", options)[1]

    def invoke(self, atlas, key):
        return subprocess.run([EXE, atlas, key], capture_output=True, timeout=30)

    def check_render(self, atlas, key, level):
        data = json.loads(atlas.read_bytes())
        sprite = data["sprites"][key]
        index = sprite["texture_index"]
        page = data["textures"][index]
        # The fixtures use aligned 1x or 2x quads, so the sampler hits one mip exactly.
        w, h = int(sprite["logical_width"]), int(sprite["logical_height"])
        x, y = sprite["x"] >> level, sprite["y"] >> level
        with Image.open(atlas.parent / page["mips"][level]["file"]) as png:
            crop = png.crop((x, y, x + w, y + h))
            if data["rendering"]["alpha_mode"] == "straight":
                crop = crop.convert("RGBa")  # Source-over onto transparent black.
            sums = ",".join(str(int(v)) for v in ImageStat.Stat(crop).sum)
        result = self.invoke(atlas, key)
        self.assertEqual(result.returncode, 0, result.stderr)
        expected = f"page={index} mips={page['mip_levels']} size={w}x{h} rgba_sum={sums}"
        self.assertEqual(result.stdout.decode().strip(), expected)
        if key == "menu_options":
            for name in ("dx12-integration.md", "dx12-integration.en.md"):
                self.assertIn(expected, (ROOT / "docs" / name).read_text(encoding="utf-8").splitlines())

    def test_bundled_sprites(self):
        for key in ("menu_start", "menu_options", "menu_exit"):
            with self.subTest(key=key):
                self.check_render(EXAMPLE, key, 0)

    def test_later_pages_with_both_alpha_modes(self):
        for mode in ("straight", "premultiplied"):
            for scale in (1, 2):
                with self.subTest(mode=mode, scale=scale):
                    atlas = self.export(mode, scale)
                    page = json.loads(atlas.read_bytes())["sprites"]["three"]["texture_index"]
                    self.assertGreater(page, 0)
                    self.check_render(atlas, "three", scale - 1)

    def test_rejects_missing_id_and_bad_mips(self):
        result = self.invoke(EXAMPLE, "missing")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"Unknown sprite ID", result.stderr)
        atlas = self.export()
        mip = atlas.parent / "atlas_1_mip1.png"
        self.assertTrue(mip.is_file())
        mip.unlink()
        result = self.invoke(atlas, "three")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(mip.name.encode(), result.stderr)
        Image.new("RGBA", (1, 1)).save(mip)
        result = self.invoke(atlas, "three")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b"PNG dimensions", result.stderr)
