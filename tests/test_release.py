import hashlib
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from PIL import Image

from atlas_generator import APP_VERSION, load_entries
from src.atlas.generator import _managed_outputs


ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = ROOT / "output" / "example"


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.metadata = json.loads((EXAMPLE / "atlas.json").read_bytes())

    def test_cli_runs_from_another_project(self):
        with tempfile.TemporaryDirectory(prefix="외부 프로젝트 ") as temp:
            project = Path(temp)
            config = {
                "source": "menu=Start",
                "output_dir": "output",
                "options": {
                    "font_path": str(ROOT / "fonts" / "NotoSansKR-Variable.ttf"),
                    "font_size": 20, "atlas_width": 256, "padding": 4,
                    "text_color": "#FFFFFF", "power_of_two_height": False,
                    "export_individual": False,
                },
            }
            (project / "config.json").write_text(json.dumps(config), encoding="utf-8")
            result = subprocess.run(
                [sys.executable, "-B", ROOT / "atlas_cli.py", "--config", "config.json"],
                cwd=project, capture_output=True, timeout=30,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            manifest = project / json.loads(result.stdout)["json"]
            self.assertEqual(manifest, project / "output" / "atlas.json")
            data = json.loads(manifest.read_bytes())
            self.assertEqual(data["generator"]["version"], APP_VERSION)
            self.assertEqual(data["sprites"]["menu"]["text"], "Start")

    def test_example_files_match_the_manifest_and_input(self):
        self.assertEqual(self.metadata["generator"]["version"], APP_VERSION)
        managed = _managed_outputs(EXAMPLE)
        self.assertEqual(set(managed), {Path("atlas.json"), Path("atlas_0.png")})
        texture = self.metadata["textures"][0]
        image_path = Path(texture["file"])
        self.assertEqual(hashlib.sha256((EXAMPLE / image_path).read_bytes()).hexdigest(), managed[image_path])
        sprites = self.metadata["sprites"]
        self.assertEqual([(key, sprite["text"]) for key, sprite in sprites.items()],
                         load_entries(ROOT / "sample_texts.json"))
        with Image.open(EXAMPLE / image_path) as image:
            w, h = image.size
            self.assertEqual((w, h), (texture["width"], texture["height"]))
            self.assertEqual(image.mode, "RGBA")
            for sprite in sprites.values():
                x, y = sprite["x"], sprite["y"]
                right, bottom = x + sprite["width"], y + sprite["height"]
                self.assertEqual(sprite["uv"], [x / w, y / h, right / w, bottom / h])
                self.assertIsNotNone(image.getchannel("A").crop((x, y, right, bottom)).getbbox())

    def test_bundled_document_links(self):
        # This test also runs inside the extracted ZIP, without developer docs.
        for name in ("README.md", "README.en.md", "CHANGELOG.md",
                     "docs/user-guide.md", "docs/user-guide.en.md",
                     "docs/troubleshooting.md", "docs/troubleshooting.en.md",
                     "docs/dx12-integration.md", "docs/dx12-integration.en.md"):
            document = ROOT / name
            text = document.read_text(encoding="utf-8")
            for link in re.findall(r"\]\(([^)]+)\)", text):
                if link.startswith(("https://", "http://")):
                    continue
                with self.subTest(document=name, link=link):
                    path, _, anchor = link.partition("#")
                    target = document.parent / path if path else document
                    self.assertTrue(target.is_file(), link)
                    if anchor:
                        headings = re.findall(r"^#+ (.+)$", target.read_text(encoding="utf-8"), re.M)
                        self.assertIn(anchor, [h.lower().replace(",", "").replace(" ", "-") for h in headings])

    def test_commands_match_across_languages(self):
        def commands(name):
            text = (ROOT / "docs" / name).read_text(encoding="utf-8")
            return re.findall(r"```powershell\n(.*?)\n```", text, re.S)

        for topic in ("troubleshooting", "dx12-integration"):
            with self.subTest(topic=topic):
                steps = commands(topic + ".md")
                self.assertTrue(steps)
                self.assertEqual(steps, commands(topic + ".en.md"))

    def test_documented_version_and_coordinates_match_the_example(self):
        self.assertIn(f"## {APP_VERSION}\n", (ROOT / "CHANGELOG.md").read_text(encoding="utf-8"))
        for suffix in (".md", ".en.md"):
            with self.subTest(document="README" + suffix):
                readme = (ROOT / ("README" + suffix)).read_text(encoding="utf-8")
                self.assertIn(f"/releases/tag/v{APP_VERSION})", readme)
                self.assertIn(f"TextExporter-v{APP_VERSION}-windows.zip", readme)
                guide = "docs/user-guide" + suffix
                self.assertIn(f"]({guide})", readme)
                self.assertIn(f"](docs/troubleshooting{suffix})", readme)
                integration = "dx12-integration" + suffix
                self.assertIn(f"](docs/{integration})", readme)
                self.assertIn(f"]({integration})", (ROOT / guide).read_text(encoding="utf-8"))
                text = (ROOT / "docs" / integration).read_text(encoding="utf-8")
                self.assertIn("](../examples/atlas_dx12.cpp)", text)
                snippet = json.loads(text.split("```json\n", 1)[1].split("```", 1)[0])
                for field, value in snippet["textures"][0].items():
                    self.assertEqual(value, self.metadata["textures"][0][field])
                for key, sprite in snippet["sprites"].items():
                    for field, value in sprite.items():
                        self.assertEqual(value, self.metadata["sprites"][key][field])
