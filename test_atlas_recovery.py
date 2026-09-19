import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import atlas_generator as atlas


class OutputRecoveryTests(unittest.TestCase):
    def test_commit_and_failure_recovery(self):
        for failure in (None, "install", "restore"):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as temporary:
                root = Path(temporary)
                output = root / "output"
                staging = root / "staging"
                output.mkdir()
                staging.mkdir()
                originals = {"atlas.json": b"old metadata", "atlas_0.png": b"old image"}
                for name, content in originals.items():
                    (output / name).write_bytes(content)
                    (staging / name).write_bytes(b"new " + content)
                metadata = {"textures": [{"file": "atlas_0.png"}]}
                real_replace = atlas.os.replace

                def replace(source, target):
                    source = Path(source)
                    if failure and source == staging / "atlas.json":
                        raise OSError("simulated install failure")
                    if (failure == "restore" and
                            source.parent.name.startswith(".text-exporter-backup-") and
                            source.name == "atlas_0.png"):
                        raise OSError("simulated restore failure")
                    return real_replace(source, target)

                with patch.object(atlas.os, "replace", side_effect=replace):
                    if failure == "restore":
                        with self.assertRaises(RuntimeError) as caught:
                            atlas._commit_staged_outputs(staging, output, metadata, metadata)
                    elif failure == "install":
                        with self.assertRaises(OSError):
                            atlas._commit_staged_outputs(staging, output, metadata, metadata)
                    else:
                        atlas._commit_staged_outputs(staging, output, metadata, metadata)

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
                        expected = content if failure else b"new " + content
                        self.assertEqual((output / name).read_bytes(), expected)


if __name__ == "__main__":
    unittest.main()
