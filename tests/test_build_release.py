import hashlib
import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
from zipfile import ZipFile

from scripts import build_release as release


class PackageTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.commit = "a" * 40
        self.timestamp = 1767225600
        self.snapshot = {name: name.encode() for name in release.FILES + release.TESTS}
        self.snapshot.update({
            "VERSION": b"1.0.0-rc.1\n",
            "run.bat": b"@echo off\n",
            "user_settings.json": b"private",
            "local.textatlas.json": b"private",
            "fonts/custom.ttf": b"private",
            "output/atlas.json": b"private",
            "output/example/extra.png": b"private",
        })
        self.folder, self.files = release.package_files(self.snapshot, self.commit)

    def test_package_has_only_runtime_files_and_bundled_assets(self):
        self.assertEqual(self.folder, "TextExporter-v1.0.0-rc.1")
        self.assertEqual(self.files["run.bat"], b"@echo off\r\n")
        self.assertIn(self.commit.encode(), self.files["START_HERE.txt"])
        for suffix in (".md", ".en.md"):
            for topic in ("user-guide", "troubleshooting", "dx12-integration"):
                guide = f"docs/{topic}{suffix}"
                self.assertIn(guide, self.files)
                self.assertIn(guide.encode(), self.files["START_HERE.txt"])
            self.assertNotIn("docs/development" + suffix, self.files)
        self.assertNotIn("RELEASING.md", self.files)
        self.assertEqual({path for path in self.files if path.startswith("examples/")},
                         {"examples/atlas_dx12.cpp"})
        self.assertNotIn(b"private", self.files.values())
        self.assertFalse(set(release.TESTS).intersection(self.files))
        self.assertFalse(any(name.startswith(("tests/", "scripts/")) for name in self.files))
        self.assertIn("LICENSE", self.files)
        fonts = [name for name in self.files if name.endswith(".ttf")]
        self.assertEqual(len(fonts), 3)
        for font in fonts:
            self.assertIn(font.split("-")[0] + "-OFL.txt", self.files)
        self.assertEqual({name for name in self.files if name.startswith("output/")},
                         {"output/example/atlas_0.png", "output/example/atlas.json"})

    def test_extracted_checks_cover_app_tests_only(self):
        expected = {path.relative_to(release.ROOT).as_posix()
                    for path in Path(__file__).resolve().parent.glob("test_*")
                    if path.suffix in (".py", ".ps1") and path.name != "test_build_release.py"}
        self.assertEqual(set(release.TESTS), expected)
        self.assertEqual(release.DIST, release.ROOT / "dist")

    def test_reproducible_zip_rejects_extra_or_changed_entries(self):
        first, second = self.root / "a.zip", self.root / "b.zip"
        release.write_zip(first, self.folder, self.files, self.timestamp)
        release.write_zip(second, self.folder, dict(reversed(self.files.items())), self.timestamp)
        self.assertEqual(first.read_bytes(), second.read_bytes())
        with ZipFile(first, "a") as archive:
            self.assertEqual(archive.infolist()[0].date_time, (2026, 1, 1, 0, 0, 0))
            archive.writestr(f"{self.folder}/user_settings.json", b"private")
        with self.assertRaises(ValueError):
            release.verify_zip(first, self.folder, self.files, self.root)
        self.files["run.bat"] = b"changed"
        with self.assertRaises(ValueError):
            release.verify_zip(second, self.folder, self.files, self.root)
        self.assertFalse((self.root / self.folder).exists())

    def test_invalid_version_and_missing_license_are_rejected(self):
        with self.assertRaises(ValueError):
            release.package_files({**self.snapshot, "VERSION": b"../bad"}, self.commit)
        del self.snapshot["fonts/NotoSansKR-OFL.txt"]
        with self.assertRaises(KeyError):
            release.package_files(self.snapshot, self.commit)

    @unittest.skipUnless(os.name == "nt", "Windows file sharing")
    def test_locked_checksum_preserves_previous_distribution(self):
        with (patch.object(release, "DIST", self.root),
              patch.object(release, "git", return_value=f"{self.commit} {self.timestamp}".encode()),
              patch.object(release, "read_snapshot", return_value=self.snapshot),
              patch.object(release, "test_extracted"), patch("builtins.print")):
            release.build()
            package = self.root / f"{self.folder}-windows.zip"
            checksum = package.with_suffix(".zip.sha256")
            previous = (package.read_bytes(), checksum.read_bytes())
            self.snapshot["run.bat"] += b"rem next build\n"
            with checksum.open("rb"), self.assertRaises(PermissionError):
                release.build()
            self.assertEqual((package.read_bytes(), checksum.read_bytes()), previous)
            self.assertEqual(set(self.root.iterdir()), {package, checksum})

    def test_second_install_failure_rolls_back_existing_and_first_builds(self):
        stage = self.root / "stage"
        stage.mkdir()
        package, checksum = stage / "app.zip", stage / "app.zip.sha256"
        rename = Path.rename

        def fail_checksum(source, target):
            if source == checksum:
                raise PermissionError("simulated checksum install failure")
            return rename(source, target)

        for existing in (False, True):
            with self.subTest(existing=existing):
                for source in (package, checksum):
                    source.write_bytes(b"new")
                    if existing:
                        (self.root / source.name).write_bytes(b"old")
                with (patch.object(release, "DIST", self.root),
                      patch.object(Path, "rename", fail_checksum),
                      self.assertRaises(PermissionError)):
                    release.publish_distribution(package, checksum)
                for name in (package.name, checksum.name):
                    if existing:
                        self.assertEqual((self.root / name).read_bytes(), b"old")
                    else:
                        self.assertFalse((self.root / name).exists())
                self.assertFalse(list(self.root.glob(".release-backup-*")))

    def test_failed_restore_retains_backup_outside_build_directory(self):
        rename = Path.rename
        with tempfile.TemporaryDirectory(dir=self.root) as temp:
            package, checksum = Path(temp) / "app.zip", Path(temp) / "app.zip.sha256"
            for source in (package, checksum):
                source.write_bytes(b"new")
                (self.root / source.name).write_bytes(b"old")

            def fail_restore(source, target):
                if source == checksum or (source.parent.name.startswith(".release-backup-")
                                          and source.name == package.name):
                    raise PermissionError("simulated failure")
                return rename(source, target)

            with (patch.object(release, "DIST", self.root),
                  patch.object(Path, "rename", fail_restore),
                  self.assertRaises(RuntimeError) as caught):
                release.publish_distribution(package, checksum)
        backup, = self.root.glob(".release-backup-*")
        self.assertIn(str(backup), str(caught.exception))
        self.assertEqual((backup / package.name).read_bytes(), b"old")
        self.assertEqual((self.root / checksum.name).read_bytes(), b"old")

    def test_failed_checks_leave_previous_distribution_intact(self):
        with (patch.object(release, "DIST", self.root),
              patch.object(release, "git", return_value=f"{self.commit} {self.timestamp}".encode()),
              patch.object(release, "read_snapshot", return_value=self.snapshot),
              patch.object(release, "test_extracted") as check,
              patch("builtins.print")):
            release.build()
            package = self.root / f"{self.folder}-windows.zip"
            checksum = package.with_suffix(".zip.sha256")
            original = package.read_bytes()
            expected = f"{hashlib.sha256(original).hexdigest()}  {package.name}\n"
            self.assertEqual(checksum.read_text(encoding="ascii"), expected)
            self.snapshot["run.bat"] = b"broken"
            check.side_effect = RuntimeError("failed checks")
            with self.assertRaises(RuntimeError):
                release.build()
            self.assertEqual(package.read_bytes(), original)
            self.assertEqual(checksum.read_text(encoding="ascii"), expected)
            self.assertEqual(set(self.root.iterdir()), {package, checksum})
