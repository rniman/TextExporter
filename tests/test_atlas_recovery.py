import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from src.atlas import generator as atlas


class OutputRecoveryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.output = Path(temp.name)
        self.font = Path(__file__).resolve().parents[1] / "fonts" / "NotoSansKR-Variable.ttf"

    def export(self, token=None, **options):
        return atlas.generate_atlas(
            [("menu_start", "시작")], self.output, atlas.AtlasOptions(self.font, **options),
            overwrite_token=token,
        )

    def test_foreign_files_require_specific_consent_and_are_backed_up(self):
        (self.output / "sprites").mkdir()
        originals = {
            "atlas.json": b'{"sprites":{"logo":{"asset":"other-project"}}}',
            "atlas_0.png": b"foreign atlas",
            "sprites/menu_start.png": b"foreign sprite",
            "sprites/logo.png": b"logo",
        }
        for name, data in originals.items():
            (self.output / name).write_bytes(data)
        with self.assertRaises(atlas.OutputConflictError) as first:
            self.export(export_individual=True)
        self.assertEqual(set(first.exception.files), set(originals) - {"sprites/logo.png"})
        for name, data in originals.items():
            self.assertEqual((self.output / name).read_bytes(), data)
        (self.output / "atlas_0.png").write_bytes(b"edited")
        with self.assertRaises(atlas.OutputConflictError) as second:
            self.export(first.exception.token, export_individual=True)
        self.export(second.exception.token, export_individual=True)
        backup, = self.output.glob(".text-exporter-backup-*")
        self.assertEqual((backup / "atlas_0.png").read_bytes(), b"edited")
        self.assertEqual((backup / "atlas.json").read_bytes(), originals["atlas.json"])
        self.assertEqual((self.output / "sprites/logo.png").read_bytes(), b"logo")

    def test_only_unchanged_managed_outputs_are_cleaned_up(self):
        self.export(export_individual=True, generate_mipmaps=True)
        sprite = self.output / "sprites/menu_start.png"
        sprite.write_bytes(b"edited")
        self.assertTrue((self.output / "atlas_0_mip1.png").exists())
        self.export(export_individual=False)
        self.assertEqual(sprite.read_bytes(), b"edited")
        self.assertFalse((self.output / "atlas_0_mip1.png").exists())
        with self.assertRaises(atlas.OutputConflictError) as error:
            self.export(export_individual=True)
        self.assertEqual(error.exception.files, ["sprites/menu_start.png"])

    def test_edited_metadata_cannot_authorize_cleanup(self):
        self.export(export_individual=True)
        path = self.output / "atlas.json"
        data = json.loads(path.read_bytes())
        data["extra"] = True
        path.write_text(json.dumps(data))
        with self.assertRaises(atlas.OutputConflictError):
            self.export(export_individual=False)
        self.assertTrue((self.output / "sprites/menu_start.png").exists())

    def test_invalid_staging_never_touches_previous_generation(self):
        self.export()
        original = {p.name: p.read_bytes() for p in self.output.iterdir()}
        render = atlas._generate_atlas_staged
        for name in ("atlas_0.png", "atlas_0_mip1.png", "sprites/menu_start.png", "atlas.json"):
            for damage in ("missing", "changed"):
                with self.subTest(name=name, damage=damage):
                    def damaged_render(entries, directory, options):
                        result = render(entries, directory, options)
                        path = directory / name
                        if damage == "missing":
                            path.unlink()
                        else:
                            path.write_bytes(b"changed")
                        return result

                    with (patch.object(atlas, "_generate_atlas_staged", damaged_render),
                          patch.object(atlas.os, "replace", wraps=atlas.os.replace) as move):
                        with self.assertRaises(OSError):
                            self.export(generate_mipmaps=True, export_individual=True)
                        move.assert_not_called()
                    self.assertEqual({p.name: p.read_bytes() for p in self.output.iterdir()}, original)

    def test_staged_file_changed_after_validation_rolls_back(self):
        self.export()
        original = {p.name: p.read_bytes() for p in self.output.iterdir()}
        rename = atlas.os.rename

        def corrupt_before_install(source, target):
            if source.name == "atlas_0.png":
                source.write_bytes(b"changed after validation")
            return rename(source, target)

        with patch.object(atlas.os, "rename", side_effect=corrupt_before_install):
            with self.assertRaisesRegex(OSError, "atlas_0.png"):
                self.export(text_color="#001122")
        self.assertEqual({p.name: p.read_bytes() for p in self.output.iterdir()}, original)

    def test_edit_during_replacement_rolls_back(self):
        self.export()
        metadata = (self.output / "atlas.json").read_bytes()
        target = self.output / "atlas_0.png"
        real_replace = atlas.os.replace

        def edit_before_move(source, destination):
            if source == target:
                target.write_bytes(b"late edit")
            return real_replace(source, destination)

        with patch.object(atlas.os, "replace", side_effect=edit_before_move):
            with self.assertRaisesRegex(OSError, "변경"):
                self.export()
        self.assertEqual(target.read_bytes(), b"late edit")
        self.assertEqual((self.output / "atlas.json").read_bytes(), metadata)

    def test_commit_and_failure_recovery(self):
        for failure in (None, "install", "restore"):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                output = root / "output"
                staging = root / "staging"
                output.mkdir()
                staging.mkdir()
                for directory, text in ((output, "old"), (staging, "new")):
                    atlas._generate_atlas_staged([("title", text)], directory, atlas.AtlasOptions(self.font))
                originals = {p.name: p.read_bytes() for p in output.iterdir()}
                replacements = {p.name: p.read_bytes() for p in staging.iterdir()}
                real_replace = atlas.os.replace
                real_rename = atlas.os.rename

                def install(source, target):
                    if failure and source == staging / "atlas.json":
                        raise OSError("simulated install failure")
                    return real_rename(source, target)

                def replace(source, target):
                    if (failure == "restore" and
                            source.parent.name.startswith(".text-exporter-backup-") and
                            source.name == "atlas_0.png"):
                        raise OSError("simulated restore failure")
                    return real_replace(source, target)

                with (patch.object(atlas.os, "replace", side_effect=replace),
                      patch.object(atlas.os, "rename", side_effect=install)):
                    if failure == "restore":
                        with self.assertRaises(RuntimeError) as caught:
                            atlas._commit_staged_outputs(staging, output)
                    elif failure == "install":
                        with self.assertRaises(OSError):
                            atlas._commit_staged_outputs(staging, output)
                    else:
                        atlas._commit_staged_outputs(staging, output)

                backups = list(output.glob(".text-exporter-backup-*"))
                if failure == "restore":
                    self.assertEqual(len(backups), 1)
                    self.assertEqual((backups[0] / "atlas_0.png").read_bytes(), originals["atlas_0.png"])
                    self.assertEqual((output / "atlas.json").read_bytes(), originals["atlas.json"])
                    self.assertIn(str(backups[0].resolve()), str(caught.exception))
                    self.assertIsInstance(caught.exception.__cause__, OSError)
                else:
                    self.assertEqual(backups, [])
                    for name, content in originals.items():
                        expected = content if failure else replacements[name]
                        self.assertEqual((output / name).read_bytes(), expected)


if __name__ == "__main__":
    unittest.main()
