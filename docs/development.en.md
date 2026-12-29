# Development

[README](../README.en.md) · [한국어](development.md) · [Release procedure (Korean)](../RELEASING.md)

These instructions assume a Git checkout on Windows. The downloadable ZIP includes the app, sample files and [user guides](user-guide.en.md). Tests, build scripts and maintainer documents stay in the repository.

## Run from source

Open Windows PowerShell 5.1 at the repository root. Use Python 3.10 or later with Pillow 10 or 11. The launcher checks the runtime, then starts the WinForms editor. The editor sends validation, preview and export jobs to `atlas_cli.py`.

```powershell
python -m pip install -r requirements.txt
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\launcher.ps1
```

## Test local changes

Run the Python suite and each Windows PowerShell test in a fresh process. The first failing command stops the sequence.

```powershell
python -m unittest discover -v
if ($LASTEXITCODE) { throw 'Python tests failed' }
foreach ($test in (Get-ChildItem -LiteralPath .\tests -Filter 'test_*.ps1' -File)) {
    powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File $test.FullName
    if ($LASTEXITCODE) { throw $test.Name }
}
```

When editing a guide, check both languages and the example JSON. The app opens the Korean guide from **? 도움말**. Keep user-facing files in [`scripts/build_release.py`](../scripts/build_release.py) under `FILES` and app tests for the extracted ZIP under `TESTS`. The build reads `HEAD`, so commit edits before checking the packaged version. See the [release procedure](../RELEASING.md) before building a ZIP.

## Optional DX12 integration test

[Build the C++ sample](dx12-integration.en.md#run-the-sample) from the repository root, then run the command below. It compares WARP channel sums to Pillow crops for the sample entries, multiple pages, both alpha modes and 1×/2× rendering. It also checks missing IDs and invalid mip files. Only this test needs the compiled sample.

```powershell
python -m unittest -v tests.dx12_integration
```

## Repository structure

```text
docs/dx12-integration*.md  DX12 integration guides
examples/atlas_dx12.cpp   Offscreen D3D12 WARP sample
requirements.txt      Python dependencies
docs/user-guide*.md   User guides bundled with the app
docs/troubleshooting*.md  Installation, upgrades and troubleshooting
RELEASING.md          Release procedure for maintainers
TextExporter.ps1      Windows GUI
VERSION               Shared app and generator version
CHANGELOG.md          Release notes
docs/screenshots/     Editor and preview screenshots
ui_layout.ps1         GUI layout
ui_theme.ps1          Light and dark control colors
workspace_settings.ps1  Personal presets and theme selection
editor_actions.ps1    History, duplication, filters, paste and shortcuts
project_actions.ps1   Project saving and change tracking
EditorGrid.cs         Row validation, duplicate ID tracking and filters
Spreadsheet.cs        Excel clipboard parsing
editor_diagnostics.ps1  Validation results and navigation
atlas_tasks.ps1       Asynchronous validation, preview and generation
atlas_preview.ps1     Preview window and sprite details
PreviewCanvas.cs      Zoom, coordinates and overlays
atlas_generator.py    Validation, packing, and image generation
atlas_cli.py          CLI called by the GUI
help_topics.json      GUI help topics
sample_texts.json     Sample text entries
fonts/                Bundled fonts and local user-added fonts
output/example/       Bundled output example
run.bat               Windows entry point
launcher.ps1          Startup checks, installation and error reporting
check_runtime.py      Python and Pillow compatibility checks
README.md             Korean documentation
README.en.md          English documentation
LICENSE               Project MIT license
```

### Build and test files

```text
scripts/build_release.py         Package a Git commit and test the extracted ZIP
tests/dx12_integration.py        Optional renderer tests (repository only)
tests/test_atlas_diagnostics.py  ID, row number, settings and mipmap tests
tests/test_atlas_recovery.py     Output collision and recovery tests
tests/test_atlas_tasks.ps1       Python CLI integration tests
tests/test_build_release.py      Packaging, checksum and rollback tests
tests/test_editor.ps1            Editor and import tests
tests/test_launcher.ps1          Startup and installation tests
tests/test_preview.ps1           Preview rendering and interaction tests
tests/test_productivity.ps1      Project, history, paste and large-table checks
tests/test_release.py            Version, example and documentation checks
tests/test_settings.ps1          Settings protection and recovery tests
tests/test_workspace.ps1         Preset and theme tests
```

A standalone EXE requires a separate packaging process. The current distribution uses a BAT launcher to keep the source easy to modify and troubleshoot.

## GitHub publishing scope

`.gitignore` excludes personal settings, personal projects, additional fonts, caches, ordinary generated output, and recovery backups. Only the three bundled fonts and their license files are allowed in `fonts`. Inside `output`, only `example/atlas.json` and `example/atlas_0.png` are allowed. Local user-added files remain on disk.

Publish files committed through Git. Compressing the entire folder in Explorer or uploading files directly through the website does not apply `.gitignore`. Do not force-add excluded files with `git add -f`.
