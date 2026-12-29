"""Build and test a Windows ZIP from the current Git commit using the standard library."""
from __future__ import annotations

import hashlib
import io
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
import zipfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"

# Enumerate individual assets even in tracked directories. A user's local settings,
# other exports, project files and additional fonts must never enter a release.
FILES = (
    "run.bat", "launcher.ps1", "check_runtime.py", "requirements.txt", "VERSION",
    "TextExporter.ps1", "atlas_cli.py", "atlas_generator.py", "src/__init__.py",
    "src/ui/ui_layout.ps1", "src/ui/ui_theme.ps1", "src/ui/workspace_settings.ps1",
    "src/ui/help_window.ps1", "src/ui/help_topics.json",
    "src/editor/editor_actions.ps1", "src/editor/editor_diagnostics.ps1",
    "src/editor/project_actions.ps1", "src/editor/EditorGrid.cs", "src/editor/Spreadsheet.cs",
    "src/atlas/__init__.py", "src/atlas/generator.py", "src/atlas/atlas_tasks.ps1",
    "src/atlas/atlas_preview.ps1", "src/atlas/PreviewCanvas.cs",
    "sample_texts.json", "output/example/atlas.json", "output/example/atlas_0.png",
    "README.md", "README.en.md", "CHANGELOG.md", "LICENSE",
    "docs/user-guide.md", "docs/user-guide.en.md",
    "docs/troubleshooting.md", "docs/troubleshooting.en.md",
    "docs/dx12-integration.md", "docs/dx12-integration.en.md", "examples/atlas_dx12.cpp",
    "docs/screenshots/editor.png", "docs/screenshots/preview.png",
    "fonts/NotoSansKR-Variable.ttf", "fonts/NotoSansKR-OFL.txt",
    "fonts/GowunBatang-Regular.ttf", "fonts/GowunBatang-OFL.txt",
    "fonts/BlackHanSans-Regular.ttf", "fonts/BlackHanSans-OFL.txt",
)
TESTS = (
    "tests/test_release.py", "tests/test_atlas_diagnostics.py", "tests/test_atlas_recovery.py",
    "tests/test_launcher.ps1", "tests/test_settings.ps1", "tests/test_editor.ps1",
    "tests/test_productivity.ps1", "tests/test_workspace.ps1", "tests/test_atlas_tasks.ps1",
    "tests/test_preview.ps1",
)


def git(*args: str) -> bytes:
    return subprocess.check_output(["git", "-c", "core.autocrlf=false", *args], cwd=ROOT)


def read_snapshot(commit: str) -> dict[str, bytes]:
    paths = FILES + TESTS
    data = git("archive", "--format=tar", commit, "--", *paths)
    with tarfile.open(fileobj=io.BytesIO(data)) as archive:
        files = {}
        for path in paths:
            entry = archive.getmember(path)
            if not entry.isfile() or not entry.size:
                raise ValueError(f"Missing or invalid release input: {path}")
            files[path] = archive.extractfile(entry).read()
        return files


def package_files(snapshot: dict[str, bytes], commit: str) -> tuple[str, dict[str, bytes]]:
    version = snapshot["VERSION"].decode("ascii").strip()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]+)?", version):
        raise ValueError(f"Invalid VERSION: {version!r}")
    folder = f"TextExporter-v{version}"
    files = {name: snapshot[name] for name in FILES}
    files["run.bat"] = files["run.bat"].replace(b"\r\n", b"\n").replace(b"\n", b"\r\n")
    guide = f"""DX12 Text Atlas Exporter v{version}
Git commit {commit}

시작하기
업데이트 전에는 기존 폴더를 보존하고 Ctrl+Shift+S로 프로젝트 사본을 저장하세요.
1. Windows에서 python --version으로 Python 3.10 이상인지 확인하세요.
2. 쓰기 가능한 새 폴더에 ZIP 전체를 풀고 run.bat을 실행하세요.
   Pillow 10 또는 11이 필요합니다. 없으면 처음 실행할 때 인터넷으로 설치합니다.
3. F5로 예제를 확인하고 Ctrl+Enter로 output 폴더에 PNG와 JSON을 생성하세요.
   기존 프로젝트를 열었다면 생성 전에 출력 폴더를 확인하세요.
설치, 업데이트, 오류 해결은 docs/troubleshooting.md를 참고하세요.
빠른 시작은 README.md, 상세 사용법은 docs/user-guide.md, 변경 이력은 CHANGELOG.md에 있습니다.
DX12 연동과 선택 사항인 C++ 예제는 docs/dx12-integration.md에서 확인하세요.

Quick start
Before upgrading, keep the old folder and save a project copy with Ctrl+Shift+S.
1. On Windows, run python --version and check for Python 3.10 or later.
2. Extract the entire ZIP into a new writable folder and open run.bat.
   Pillow 10 or 11 is required. First launch downloads it if missing.
3. Press F5 to preview and Ctrl+Enter to generate PNG and JSON files in output.
   If you opened an existing project, check its output path before exporting.
For installation, upgrades and errors, see docs/troubleshooting.en.md.
See README.en.md for a quick start, docs/user-guide.en.md for instructions and CHANGELOG.md for release notes.
See docs/dx12-integration.en.md for DirectX 12 integration and the optional C++ sample.
"""
    files["START_HERE.txt"] = guide.replace("\n", "\r\n").encode("utf-8-sig")
    return folder, files


def write_zip(path: Path, folder: str, files: dict[str, bytes], commit_time: int) -> None:
    # Use the commit's UTC time so the ZIP is independent of local checkout times.
    timestamp = time.gmtime(commit_time)[:6]
    with zipfile.ZipFile(path, "x") as archive:
        for name in sorted(files):
            entry = zipfile.ZipInfo(f"{folder}/{name}", timestamp)
            entry.create_system = 0
            entry.external_attr = 0x20
            archive.writestr(entry, files[name], compress_type=zipfile.ZIP_DEFLATED)


def verify_zip(path: Path, folder: str, files: dict[str, bytes], destination: Path) -> Path:
    with zipfile.ZipFile(path) as archive:
        if archive.namelist() != [f"{folder}/{name}" for name in sorted(files)]:
            raise ValueError("Unexpected, missing or duplicate ZIP members")
        for name, content in files.items():
            if archive.read(f"{folder}/{name}") != content:
                raise ValueError(f"ZIP contents differ from release input: {name}")
        archive.extractall(destination)
    return destination / folder


def test_extracted(app: Path, snapshot: dict[str, bytes]) -> None:
    env = os.environ.copy()
    env.pop("PYTHONPATH", None)
    # Let Windows PowerShell 5.1 resolve its own modules when started from pwsh.
    env.pop("PSMODULEPATH", None)
    env["PATH"] = str(Path(sys.executable).parent) + os.pathsep + env["PATH"]
    env["PYTHONDONTWRITEBYTECODE"] = "1"

    def run(*command: str) -> None:
        subprocess.run(command, cwd=app, env=env, check=True, timeout=180)

    run(sys.executable, "check_runtime.py")
    # Only the disposable extraction receives the tests from the same commit.
    (app / "tests").mkdir()
    for name in TESTS:
        (app / name).write_bytes(snapshot[name])
    run(sys.executable, "-m", "unittest", "discover", "-s", "tests", "-v")
    for name in TESTS:
        if name.endswith(".ps1"):
            run("powershell.exe", "-NoProfile", "-STA", "-ExecutionPolicy", "Bypass", "-File", name)


def publish_distribution(package: Path, checksum: Path) -> None:
    """Keep both previous artifacts recoverable until the pair is installed."""
    # Outside the disposable build tree so a failed rollback preserves originals.
    backup = Path(tempfile.mkdtemp(prefix=".release-backup-", dir=DIST))
    saved: list[Path] = []
    installed: list[Path] = []
    try:
        for source in (package, checksum):
            target = DIST / source.name
            if target.is_symlink() or (target.exists() and not target.is_file()):
                raise OSError(f"Invalid distribution path: {target}")
            if target.exists():
                target.rename(backup / target.name)
                saved.append(target)
        for source in (package, checksum):
            target = DIST / source.name
            source.rename(target)
            installed.append(target)
    except (OSError, KeyboardInterrupt) as error:
        failures = []
        for target in reversed(installed):
            try:
                target.unlink(missing_ok=True)
            except OSError as exc:
                failures.append(str(exc))
        for target in reversed(saved):
            try:
                (backup / target.name).rename(target)
            except OSError as exc:
                failures.append(str(exc))
        if failures:
            raise RuntimeError(
                f"Release rollback failed. Recovery folder: {backup}\n" + "\n".join(failures)
            ) from error
        backup.rmdir()
        raise
    shutil.rmtree(backup)


def build() -> None:
    commit, timestamp = git("show", "-s", "--format=%H %ct", "HEAD").decode("ascii").split()
    print(f"Packaging committed files from {commit}", flush=True)
    snapshot = read_snapshot(commit)
    folder, files = package_files(snapshot, commit)
    DIST.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".build-", dir=DIST) as temp:
        package = Path(temp) / f"{folder}-windows.zip"
        write_zip(package, folder, files, int(timestamp))
        app = verify_zip(package, folder, files, Path(temp) / "배포 검사")
        test_extracted(app, snapshot)
        digest = hashlib.sha256(package.read_bytes()).hexdigest()
        checksum = package.with_suffix(".zip.sha256")
        checksum.write_text(f"{digest}  {package.name}\n", encoding="ascii", newline="\n")
        publish_distribution(package, checksum)
        print(f"Verified {len(files)} files: {DIST / package.name}\nSHA-256: {digest}")


if __name__ == "__main__":
    build()
