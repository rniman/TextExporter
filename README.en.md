# DX12 Text Atlas Exporter

[한국어](README.md) · English

Export fixed game text, such as menu labels and dialogue, as **transparent PNG atlases and JSON with UV coordinates for DX12**. Look up a text ID to find its texture page and display rectangle.

**[Download v1.0.1 for Windows](https://github.com/rniman/TextExporter/releases/tag/v1.0.1)** · [Installation and troubleshooting](docs/troubleshooting.en.md) · [User guide](docs/user-guide.en.md) · [Changelog](CHANGELOG.md)

![Preview of the Options label with UV bounds and padding visible](docs/screenshots/preview.png)

## Quick start

On Windows, make sure `python` runs [Python 3.10 or later](docs/troubleshooting.en.md#first-launch). The app uses Korean labels and requires Pillow 10 or 11. If Pillow is missing, the launcher needs internet access to install it on first use.

1. Download `TextExporter-v1.0.1-windows.zip` from the release **Assets** and extract everything into a new writable folder.
2. Double-click `run.bat`. The editor opens with three [sample entries](sample_texts.json).
3. Select the second row, `menu_options`, and press `F5` to pin **환경 설정** (Options) in the preview.
4. Press `Ctrl+Enter` to export. Open the output folder from the completion dialog and check the two files below.

| Default output | Contents |
| --- | --- |
| [`output/atlas_0.png` sample](output/example/atlas_0.png) | One transparent 1024 × 64 texture containing all three labels |
| [`output/atlas.json` sample](output/example/atlas.json) | Texture page, UV coordinates and display dimensions for each ID |

Press `Ctrl+S` to save your text and settings as a project. [When upgrading](docs/troubleshooting.en.md#upgrade), open a copy and check the output path to avoid overwriting previous exports.

## Use your own text

| Task | User guide |
| --- | --- |
| Paste multiple rows from Excel or import TXT and JSON | [Text entries and shortcuts](docs/user-guide.en.md#text-entries) |
| Add fonts and adjust sprite dimensions to fit your text | [Fonts](docs/user-guide.en.md#fonts) · [Dimensions and layout](docs/user-guide.en.md#dimensions-and-layout) |
| Search across pages and inspect UV bounds and padding | [Preview and validation](docs/user-guide.en.md#preview-and-validation) |
| Configure alpha modes and mipmaps | [Rendering quality](docs/user-guide.en.md#rendering-quality) |
| Draw a label by ID in a game | [DX12 integration guide](docs/dx12-integration.en.md) · [C++ sample](examples/atlas_dx12.cpp) |
| Reopen a project or recover damaged settings | [Settings and projects](docs/user-guide.en.md#settings-projects-and-help) |

To run from source or test changes, see the [development guide on GitHub](https://github.com/rniman/TextExporter/blob/main/docs/development.en.md).

## License

Python and Pillow are installed separately and retain their respective licenses.

The code and documentation use the [MIT License](LICENSE). Each bundled font uses the SIL Open Font License 1.1. Include the corresponding copyright and license file when redistributing a font.

[Noto Sans KR](fonts/NotoSansKR-OFL.txt) · [Gowun Batang](fonts/GowunBatang-OFL.txt) · [Black Han Sans](fonts/BlackHanSans-OFL.txt)
