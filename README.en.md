# DX12 Text Atlas Exporter

[한국어](README.md) | English

**[v1.0.0 · Download for Windows](https://github.com/rniman/TextExporter/releases/tag/v1.0.0)** · [Changelog](CHANGELOG.md) · [Sample PNG](output/example/atlas_0.png) · [Sample JSON](output/example/atlas.json)

A Windows tool that exports fixed text strings as transparent PNG textures and UV metadata for DX12. Edit strings in a WinForms GUI and generate atlases with Python/Pillow.

![Editor with the default font and three menu entries, with the Options row selected](docs/screenshots/editor.png)

## Quick start

Requires Windows and Python 3.10 or later. Python must be available through the `python` command. An internet connection is required to install Pillow (`>=10.0,<12`) for the first time.

1. Extract all files from `TextExporter-v1.0.0-windows.zip` into a new writable folder. Double-click `run.bat` to launch the app and install Pillow if needed.
2. Select a font and an output folder.
3. Enter IDs and text in the table.
4. Click **Preview + Validate (미리보기 + 검사)**.
5. Click **Generate PNG + JSON (PNG + JSON 생성)**.

On first launch the table contains three [sample entries](sample_texts.json). Select the second row and press `F5` to pin **Options (환경 설정)** in the preview. The defaults use Noto Sans KR at 36px, a 1024px atlas width, 6px padding, 1× render scale and Straight Alpha.

To install dependencies and launch manually:

```powershell
python -m pip install -r requirements.txt
powershell -NoProfile -STA -ExecutionPolicy Bypass -File .\launcher.ps1
```

The launcher checks Python, Pillow, font rendering and PNG support. If the installed Pillow version is outside the supported range, it leaves it unchanged. Run the commands above in a separate virtual environment. Startup errors include the location of a log in the temporary folder. The GUI uses Korean labels.

## Interface

- **Font and text (글꼴과 문장):** font, color, alignment, and sprite dimensions.
- **Atlas layout (아틀라스 배치):** page dimensions, padding, and packing mode.
- **Rendering and output (렌더링과 출력):** alpha mode, render scale, individual PNGs, and mipmaps.
- Use the central table to search, edit, import, and export entries.
- Set the output folder at the bottom, then preview or generate the atlas.

Use **Collapse settings (설정 접기)** to make more room for the table. **Expand settings (설정 펼치기)** restores the selected tab. The app remembers this preference locally.

Click **프리셋 저장** beside the settings tabs to save font, sprite, layout and rendering options. Select a preset and click **적용** to apply it. Choose **기본 설정** to restore the defaults. Entries and the output folder stay unchanged. Overwriting or deleting a personal preset requires confirmation.

Use **다크 모드** or **라이트 모드** to switch the editor and preview window theme. The preview background and exported PNG colors stay unchanged. Themes and personal presets are stored only in `user_settings.json`.

Enter **Text color (글자색)** as `#RRGGBB` (opaque) or `#RRGGBBAA`. The swatch shows transparency against a checkerboard. The final AA pair and **Alpha (알파)** control stay in sync. Alpha ranges from 0 (transparent) to 255 (opaque). Picking a new RGB color preserves alpha.

The footer shows the current stage and elapsed time during preview and generation. Editing, starting a second job and closing the window are disabled until the job finishes.

## Fonts

The selector displays each font as `Family name (filename)`.

- **Add (추가):** copies a TTF/OTF/TTC file into `fonts` and selects it. Duplicate filenames receive `_2`, `_3`, and similar suffixes.
- **Delete (삭제):** removes a user-added font after confirmation.
- **Open folder (폴더 열기):** opens the font and license files in Explorer.

The bundled fonts are Noto Sans KR Variable, Gowun Batang Regular, and Black Han Sans Regular, all under the SIL Open Font License 1.1. Bundled fonts and their licenses are protected from deletion in the app. User-added fonts are ignored by Git.

Projects store only the font filename. To open a project on another PC, add the same font to its `fonts` folder.

## Text entries

### IDs and text

An ID is the stable name used by game code to find an entry. The text is what appears in the PNG.

```text
menu_start=Start Game
menu_exit=Exit Game
```

Keep `menu_start` unchanged when editing or translating its text. IDs may contain only ASCII letters, digits, underscores (`_`), and hyphens (`-`). IDs differing only in case and Windows reserved filenames such as `CON`, `NUL`, and `COM1` are rejected to prevent filename collisions.

The table supports adding rows, deleting multiple selected rows, and searching IDs or text. Duplicate IDs are highlighted in orange; empty or invalid values are highlighted in light red.

### Search and edit history

Click **검색** or press Ctrl+F to filter by ID or text. Combine this with **오류 N행** to show matching error rows. The search bar shows the visible and total row counts. Click **×** or **필터 초기화** to clear filters. **Saving, exporting, previewing and generating include hidden rows.**

**Duplicate (복제)** creates copies with unique IDs ending in `_copy` or a numbered variation. Undo and redo cover the latest 30 cell edits, additions, duplications, deletions, pastes and imports. A new edit clears redo history. Opening another project or exiting clears both histories.

To paste from Excel, clear filters, click a starting cell once and press Ctrl+V. A single column fills the selected column. For two columns, start in ID and paste IDs and text together. Pasting overwrites existing cells and appends rows as needed. Line breaks inside cells are preserved and the entire paste is one undo step. While typing inside a cell, Ctrl+V uses normal text paste.

| Shortcut | Action |
| --- | --- |
| Ctrl+S / Ctrl+O | Save / open project |
| Ctrl+Shift+S | Save As |
| Ctrl+F | Open search |
| Enter / Shift+Enter / Esc in search | Next match / previous match / clear filters |
| Ctrl+D | Duplicate selected rows |
| Ctrl+Z / Ctrl+Y | Undo / redo |
| Ctrl+V | Paste an Excel range starting at the selected cell |
| F5 | Preview and validate |
| Ctrl+Enter | Generate PNG and JSON |

### Import and export

- TXT: one `ID=text` entry per line.
- JSON object: `{"menu_start": "Start Game"}`.
- JSON array: `[{"id": "menu_start", "text": "Start Game"}]`.

Choose **Import (가져오기)** and select a TXT or JSON file. If the table already contains entries, choose **Append (목록에 추가)**, **Replace all (전체 교체)**, or **Cancel (취소)**. Duplicates stay in the table for correction. Use **Export (내보내기)** to save the table as TXT or JSON.

The toolbar counts nonblank entries and rows with errors. A row with several errors counts once. Both the Delete key and the delete button ask for confirmation before removing selected rows.

TXT treats a leading `#` as a comment and the first `=` as a separator. Correct IDs such as `#temp` and `menu=start` before exporting TXT. The text itself can contain `=`.

### Finding and fixing errors

- Input checks run when you finish editing a cell. Invalid or duplicate IDs and missing values block preview and generation. You can still save the project.
- Preview and generation check rendering constraints, including dimensions and font coverage. Changing an entry or a relevant setting clears stale results and marks the rendering check as pending.
- Open **검사 결과 보기** below the table. Click an error or warning, or select it and press Enter, to jump to the cell or settings tab. Filters clear if they hide the target. Row numbers include blank rows and match the editor.

### Multiline text

Press `Shift+Enter` in a text cell or type `\n` to insert a line break within one sprite.

```text
dialog_exit=Exit the game?\nUnsaved progress will be lost.
```

- **Text alignment (문장 정렬):** left, center, or right alignment relative to the longest line.
- **Line spacing (줄 간격):** extra pixels between lines.

All lines in an entry share one UV rectangle. TXT stores line breaks as `\n`. Projects preserve what you typed. The final `atlas.json` stores actual line breaks in `text` and includes `line_count`.

## Dimensions and layout

### Atlas width and automatic trimming

Atlas width is the maximum width of each page. Start with `1024` for typical UI text or `2048` for many entries or long strings. If an entry including padding exceeds this width, choose a larger width.

With **Trim width (폭 자동 맞춤)** enabled, the configured width is a packing limit and the final PNG width shrinks to the occupied area. UVs are recalculated using the final width. All pages share the same width. DX12 supports non-power-of-two texture widths.

### Sprite dimensions

- **Fit to text (글자 맞춤):** uses the actual text bounds for each sprite's UV rectangle.
- **Fixed size (고정 크기):** places every entry inside a transparent area of the same width and height.

In fixed-size mode, **Text alignment (문장 정렬)** controls horizontal placement, while **Vertical alignment (세로 정렬)** selects top, center, or bottom placement. Dimensions are logical sizes: a `512 × 128` sprite at `2×` render scale occupies `1024 × 256px` in the texture. JSON fields `logical_width` and `logical_height` retain the specified logical dimensions.

Padding is outside the fixed sprite area and separates entries in the atlas. With individual PNG export enabled, fixed-size sprites use the specified dimensions multiplied by the render scale. Text that exceeds its area produces a validation error instead of being clipped.

### Layout modes

- **Efficient packing (효율적 패킹):** places the next entry in the remaining space of a row to save space.
- **Centered rows (가로 중앙 배치):** places each entry on its own row, centered horizontally. This is easy to inspect but may increase page height and page count.

Text alignment controls lines inside a sprite. Layout mode controls where the completed sprite sits in the atlas. These settings are independent.

### Padding and page height

Padding adds transparent space between entries to reduce neighboring text bleeding during linear filtering. A typical value is `4–8px`. Padding is not included in a sprite's `width` or `height`.

Entries that exceed the **Maximum page height (페이지 최대 높이)** are split across `atlas_0.png`, `atlas_1.png`, and so on. **Power-of-two height (높이를 2의 거듭제곱으로)** rounds page heights up to values such as `64`, `128`, and `256`, subject to the configured maximum height.

## Preview and validation

![Dark preview showing the menu_options search result with UV and padding guides](docs/screenshots/preview.png)

This example shows `menu_options` at 200% zoom with **UV 경계** and **패딩** enabled. Click **UV 복사** to copy the pinned sprite's UVs or **표로 이동** to edit its text.

**Preview + Validate (미리보기 + 검사)** checks for:

- Empty values, invalid IDs, and duplicate IDs.
- Text wider than the atlas.
- Text larger than its fixed sprite area.
- Characters that may not be supported by the selected font.
- Dimensions exceeding the D3D12 maximum 2D texture size.
- Unreadable fonts and invalid colors.

The preview opens in **Fit to window (화면 맞춤)** mode. The header shows the filename, actual page dimensions, and page and total entry counts. Page 1 corresponds to `atlas_0.png` and JSON `texture_index` 0.

Select an entry in the table and press F5 to open its page with the sprite pinned. Search matches also pin automatically. Click the pinned sprite again to resume hover inspection.

| Control | Action |
| --- | --- |
| Mouse wheel, − / +, zoom list | Zoom from 5% to 800% in manual mode. |
| 100% / 맞춤 | Switch between actual pixels and fit to window. |
| Ctrl+F | Search IDs or text across all pages. Press Enter or Shift+Enter for the next or previous match. |
| 선택 맞춤 | Center the pinned sprite and adjust the zoom to fit it. |
| ID 복사 / UV 복사 | Copy the pinned ID or the UV array from `atlas.json`. |
| Double-click / 표로 이동 | Close the preview and jump to the text cell, clearing filters if needed. |
| Drag | Pan the image. |
| UV 경계 / 패딩 | Show sprite bounds in cyan and scaled padding in orange. |
| Hover / click | Inspect the ID, text, pixel position, dimensions and UV coordinates. Click to pin the details and click again to release. |
| 배경 / 색 선택 | Check transparency against a gray or black-and-white checkerboard, black, white, green or a custom color. |

Backgrounds and guides only appear in the preview. Click **PNG + JSON 생성** or press Ctrl+Enter to generate all pages. The preview closes and the app runs the same validation and warning checks as the main window before writing to the selected output folder. **Close (닫기)** or Esc returns without generating files.

## Rendering quality

### Alpha modes

| Mode | DX12 SrcBlend | DX12 DestBlend | Use |
| --- | --- | --- | --- |
| Straight Alpha | `SRC_ALPHA` | `INV_SRC_ALPHA` | Default; standard transparent PNGs |
| Premultiplied Alpha | `ONE` | `INV_SRC_ALPHA` | Pipelines that expect RGB multiplied by alpha |

The selected mode and recommended blend values are recorded under `rendering` in `atlas.json`.

### Color bleed

For Straight Alpha, color bleed extends text RGB into fully transparent pixels to reduce dark edges during linear filtering. Alpha and text dimensions remain unchanged. Use a value no greater than the padding. Color bleed is not applied to Premultiplied Alpha.

### Render scale and mipmaps

Render scale generates text, padding, line spacing, and color bleed at `1×` to `4×` resolution. Use `logical_width` and `logical_height` from the JSON for DX12 quad dimensions, and use the UVs as provided. Higher scales increase file sizes and may increase page counts.

**Generate PNG mipmap chain (PNG 밉맵 체인 생성)** creates downscaled files such as `atlas_0_mip1.png` and `atlas_0_mip2.png`, continuing to `1×1`. Upload these files in order as mip subresources of the same DX12 resource.

For 3D text with very large changes in display size, SDF/MSDF is more suitable than this high-resolution raster approach.

## Output and DX12 integration

- `atlas_N.png`: transparent RGBA8 texture pages for GPU upload.
- `atlas.json`: pages, sprite pixel rectangles, UVs, logical dimensions, and rendering settings.
- `sprites/ID.png`: created when individual PNG export is enabled.

The UV origin is the top-left corner. Look up an entry by ID in `sprites`, select the page indicated by `texture_index`, and draw a quad using its `[u0, v0, u1, v1]` UV rectangle.

This excerpt from the [bundled JSON](output/example/atlas.json) uses the same `menu_options` entry as the preview. Its rectangle starts at (158, 6) and measures 140 × 33px on the [1024 × 64 PNG](output/example/atlas_0.png).

```json
{
  "textures": [
    {"index": 0, "file": "atlas_0.png", "width": 1024, "height": 64}
  ],
  "sprites": {
    "menu_options": {
      "texture_index": 0,
      "uv": [0.154296875, 0.09375, 0.291015625, 0.609375],
      "logical_width": 140.0,
      "logical_height": 33.0
    }
  }
}
```

After generation, the result dialog can open a PNG, `atlas.json`, or the output folder. A bundled example is available in `output/example`; ordinary generated output is ignored by Git.

### Safe regeneration

All PNGs and JSON are completed in a temporary staging directory inside the output folder. Existing managed files are then backed up and replaced. If replacement fails, the app attempts to restore the previous output. JSON is installed last to reduce the chance of mismatched textures and metadata.

The `generator` section of `atlas.json` records the generator name, format version and SHA-256 checksums. Only matching outputs are automatically replaced or removed. When names collide with older, unrelated or edited files, choose **No** to cancel or **Yes** to keep the originals in a `.text-exporter-backup-*` folder and replace the files. Click **Open originals (교체 전 원본 열기)** in the completion dialog to inspect the backup. Unverified stale files are left in place.

If restoration also fails, unrecovered originals are preserved in a `.text-exporter-backup-*` directory inside the output folder. The error message includes its absolute path. Inspect the backup and error details and recover the output before using it.

## Settings, projects, and help

To protect autosaved work, only one editor can run from each application folder. A second launch asks you to use the existing window. The lock is released when the app exits. You can leave the empty `user_settings.json.lock` file in place.

When the window closes normally, options, text entries, the output path, window dimensions, and preview state are saved to `user_settings.json` and restored on the next launch. This personal settings file is ignored by Git. Save errors display the path and reason.

The app writes a temporary file before replacement and keeps the previous settings in `user_settings.json.bak`. On a load failure, it preserves the original, tries to copy it to `user_settings.recovery-*.json` and pauses autosave. For damaged settings it tries to load the previous backup. Newer versions stay untouched. Use **Save As** to keep your work. Close the app, repair or rename the original file and restart to resume autosave.

The repository does not include personal settings. A fresh checkout starts with defaults defined in the code: Noto Sans KR, font size 36, atlas width 1024, padding 6, render scale 1×, Straight Alpha, and three sample entries. The default output directory is `output` inside the application folder; no personal absolute path is included in the distributed settings.

**Open (열기)** asks before replacing the current entries and settings. **Save (저장)** writes to the active project file. New and automatically restored sessions ask for a destination on first save. **Save As (다른 이름으로 저장)** switches to the new file. Git ignores personal `*.textatlas.json` files.

A `*` before the project name indicates unsaved edits to entries or output options. Saving local settings leaves the project file unchanged. Closing a modified project with an associated file prompts you to save it.

Version 3 projects and local settings store IDs and text separately in an `entries` array, preserving blank rows, invalid IDs, whitespace and line breaks. Saving an older project upgrades it to version 3. Use **Save As** to keep the original for older app versions.

Legacy `source` projects with only one identifier (the `DX12TextAtlasProject` format marker or numeric version 1 or 2) open as drafts and prompt for a destination on first save. Use **Import (가져오기)** for JSON text dictionaries without either identifier. This preserves `source` as an entry ID.

The editor and **Help (? 도움말)** title bars show the app version. **README 열기** opens the Korean README and **변경 이력** opens the [changelog](CHANGELOG.md). In the exported JSON, `generator.version` identifies the app release and `generator.format_version` identifies the output format.

## Repository structure

```text
TextExporter.ps1      Windows GUI
VERSION               Shared app and generator version
CHANGELOG.md          Release notes
docs/screenshots/     Editor and preview screenshots
ui_layout.ps1         GUI layout
ui_theme.ps1          Light and dark control colors
workspace_settings.ps1  Personal presets and theme selection
test_workspace.ps1    Preset and theme tests
editor_actions.ps1    History, duplication, filters, paste and shortcuts
project_actions.ps1   Project saving and change tracking
EditorGrid.cs         Row validation, duplicate ID tracking and filters
Spreadsheet.cs        Excel clipboard parsing
test_productivity.ps1 Project, history, paste and large-table checks
editor_diagnostics.ps1  Validation results and navigation
atlas_tasks.ps1       Asynchronous validation, preview and generation
atlas_preview.ps1     Preview window and sprite details
PreviewCanvas.cs      Zoom, coordinates and overlays
test_editor.ps1       Editor and import tests
test_atlas_tasks.ps1  Python CLI integration tests
test_preview.ps1      Preview rendering and interaction tests
test_atlas_diagnostics.py  ID, row number and settings tests
atlas_generator.py    Validation, packing, and image generation
atlas_cli.py          CLI called by the GUI
help_topics.json      GUI help topics
sample_texts.json     Sample text entries
fonts/                Bundled fonts and local user-added fonts
output/example/       Bundled output example
run.bat               Windows entry point
launcher.ps1          Startup checks, installation and error reporting
check_runtime.py      Python and Pillow compatibility checks
test_launcher.ps1     Startup and installation tests
test_settings.ps1     Settings protection and recovery tests
test_atlas_recovery.py  Output collision and recovery tests
test_release.py       Version, example and documentation checks
README.md             Korean documentation
README.en.md          English documentation
LICENSE               Project MIT license
```

A standalone EXE requires a separate packaging process. The current distribution uses a BAT launcher to keep the source easy to modify and troubleshoot.

## GitHub publishing scope

`.gitignore` excludes personal settings, personal projects, additional fonts, caches, ordinary generated output, and recovery backups. Only the three bundled fonts listed below and their license files are allowed in `fonts` (plus the empty `.gitkeep` placeholder). Inside `output`, only `example/atlas.json` and `example/atlas_0.png` are allowed. Local user-added files remain on disk.

Publish files committed through Git. Compressing the entire folder in Explorer or uploading files directly through the website does not apply `.gitignore`. Do not force-add excluded files with `git add -f`.

## License

The project's source code and documentation are licensed under the [MIT License](LICENSE), copyright © 2026 rniman. The standard license text is available from the [Open Source Initiative](https://opensource.org/license/mit).

Bundled fonts are covered by their own SIL Open Font License 1.1 rather than the project's MIT license. Include the corresponding copyright and license file when redistributing a font.

| Bundled font | License file |
| --- | --- |
| `NotoSansKR-Variable.ttf` | [NotoSansKR-OFL.txt](fonts/NotoSansKR-OFL.txt) |
| `GowunBatang-Regular.ttf` | [GowunBatang-OFL.txt](fonts/GowunBatang-OFL.txt) |
| `BlackHanSans-Regular.ttf` | [BlackHanSans-OFL.txt](fonts/BlackHanSans-OFL.txt) |

User-added fonts are not part of the repository distribution. Python and Pillow are not bundled in this repository and retain their respective licenses.
