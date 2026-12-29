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

Run the app and CLI from their existing entry points. External Python scripts can still import `atlas_generator`. Keep the entire `src/` directory with the app. Settings, fonts and the default output directory remain at the application root.

```text
run.bat                             Windows entry point
launcher.ps1                        Startup checks, installation and error reporting
check_runtime.py                    Python and Pillow compatibility checks
requirements.txt                    Python dependencies
TextExporter.ps1                    Windows GUI
atlas_cli.py                        CLI called by the GUI
atlas_generator.py                  Public Python API
VERSION                             Shared app and generator version
sample_texts.json                   Sample text entries
fonts/                              Bundled fonts and local user-added fonts
output/example/                     Bundled output example

src/ui/help_topics.json             GUI help topics
src/ui/help_window.ps1              Help window and documentation links
src/ui/ui_layout.ps1                GUI layout
src/ui/ui_theme.ps1                 Light and dark control colors
src/ui/workspace_settings.ps1       Personal presets and theme selection

src/editor/editor_actions.ps1       History, duplication, filters, paste and shortcuts
src/editor/editor_diagnostics.ps1   Validation results and navigation
src/editor/EditorGrid.cs            Row validation, duplicate ID tracking and filters
src/editor/project_actions.ps1      Project saving and change tracking
src/editor/Spreadsheet.cs           Excel clipboard parsing

src/atlas/atlas_preview.ps1         Preview window and sprite details
src/atlas/atlas_tasks.ps1           Asynchronous validation, preview and generation
src/atlas/generator.py              Validation, packing, and image generation
src/atlas/PreviewCanvas.cs          Zoom, coordinates and overlays

CHANGELOG.md                        Release notes
LICENSE                             Project MIT license
README.en.md                        English documentation
README.md                           Korean documentation
RELEASING.md                        Release procedure for maintainers
docs/dx12-integration*.md           DX12 integration guides
docs/screenshots/                   Editor and preview screenshots
docs/troubleshooting*.md            Installation, upgrades and troubleshooting
docs/user-guide*.md                 User guides bundled with the app
examples/atlas_dx12.cpp             Offscreen D3D12 WARP sample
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
