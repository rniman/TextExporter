# Installation and troubleshooting

[Quick start](../README.en.md) · [User guide](user-guide.en.md) · [한국어](troubleshooting.md)

| Symptom or task | Start here |
| --- | --- |
| New installation or no window appears | [First launch](#first-launch) |
| Move existing work to a new version | [Upgrade](#upgrade) |
| Python is missing or Microsoft Store opens | [Python path](#python-path) |
| Pillow installation, version, font or PNG error | [Runtime check](#runtime-check) · [Virtual environment](#virtual-environment) |
| Another instance is running or files cannot be saved | [Folders and permissions](#folders-and-permissions) |
| Settings cannot be read or autosave is paused | [Recover settings](#recover-settings) |

## First launch

1. Install [Python for Windows](https://www.python.org/downloads/windows/). The app needs Python 3.10 or later and Pillow 10 or 11. For a new installation, Python 3.13 is a tested choice. With the Python install manager, run `py install 3.13` in PowerShell.
2. In the [latest release](https://github.com/rniman/TextExporter/releases/latest), expand **Assets** and download the file ending in `-windows.zip`. The matching `.sha256` file contains the checksum.
3. Extract the entire ZIP to a new writable location such as your Documents folder. The application folder contains `run.bat`, `launcher.ps1`, `requirements.txt` and `fonts`.
4. Double-click `run.bat`. If Pillow is missing, the first launch needs internet access to install it. If other projects share this Python installation, consider setting up a [virtual environment](#virtual-environment) first.
5. With the three sample rows visible, press `F5` to preview and `Ctrl+Enter` to export. Look for `output\atlas_0.png` and `output\atlas.json`. The files inside `output\example` are bundled samples.

Run the commands below from the application folder. In File Explorer, type `powershell` in the address bar and press Enter to open PowerShell there.

## Upgrade

1. In the old app, press `Ctrl+Shift+S` to save a `.textatlas.json` copy outside the application folder, then close the app. Keep the previous folder and outputs until you have verified the upgrade.
2. Extract the new version to its own folder. Register custom fonts in the new app using **Add (추가)**. The project stores only font filenames.
3. Open the copy with `Ctrl+O`. **The project may still point to your previous output folder.** Choose an empty folder, check the font and text with `F5`, then export with `Ctrl+Enter`.
4. Check the output and press `Ctrl+S` to save the new path in the copy. Saving writes project format 3. Keep the original project for use with the previous app.

Themes and personal presets are stored separately in `user_settings.json`. Recreate them in the new installation if needed.

## Python path

The launcher uses the first `python.exe` it finds on PATH. Check these commands even if `py` works.

```powershell
Get-Command python.exe -CommandType Application -All | Select-Object -ExpandProperty Source
python.exe --version
python.exe -m pip --version
```

- If no path appears or the Store opens, check **Manage app execution aliases** in the [Python for Windows guide](https://docs.python.org/3/using/windows.html#troubleshooting). For a traditional installation, open **Edit environment variables for your account** and add the folder containing `python.exe` to your user **Path**. Keep existing entries and repeat the check in a fresh PowerShell window.
- If multiple paths appear, check the first path and version. To select a different Python, use its full path when creating the virtual environment. For paths with spaces, use the form `& "C:\Path To\python.exe" -m venv .venv`.
- If only `pip` is missing, check your Python installation options or create a virtual environment below.

## Runtime check

```powershell
python.exe .\check_runtime.py
$LASTEXITCODE
```

| Exit code | Meaning and action |
| --- | --- |
| `0` | The required modules loaded. Run `.\run.bat`. |
| `10` | Python is older than 3.10. Check the [Python path](#python-path). |
| `11` | Pillow is missing. Check internet access and pip, run `python.exe -m pip install -r .\requirements.txt` and repeat the check. |
| `12` | The installed Pillow version is unsupported. The launcher leaves it unchanged. Use a [virtual environment](#virtual-environment). |
| `13` | FreeType or zlib is unavailable for font rendering or PNG support. Install Pillow in a fresh virtual environment. |

For `No matching distribution`, check whether a supported Pillow version is available for the selected Python. For other errors or exceptions, check the [error log](#error-log).

## Virtual environment

Use a [virtual environment](https://docs.python.org/3/library/venv.html) for this app only. Start in a new application folder without an existing `.venv`. Run each line separately and stop if a command fails.

```powershell
python.exe -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r .\requirements.txt
.\.venv\Scripts\python.exe .\check_runtime.py
$LASTEXITCODE
```

If the result is `0`, launch with the command below. **Use this command on subsequent launches too.** Double-clicking `run.bat` in File Explorer does not inherit the virtual environment from a separate terminal.

```powershell
cmd.exe /d /c "call .venv\Scripts\activate.bat && run.bat"
```

## Folders and permissions

- **Already running (이미 실행 중)** — Return to the existing window. The empty `user_settings.json.lock` file remains after exit. Leave it in place.
- **Startup or autosave failure** — If you are editing, first save a copy to a writable location with `Ctrl+Shift+S`. Close the app and check write access and free space in the application folder. If needed, extract a fresh copy under Documents.
- **PNG or JSON export failure** — Close programs using the files and try an empty output folder. If rollback fails, preserve the `.text-exporter-backup-*` folder shown in the error and follow the [output recovery instructions](user-guide.en.md#safe-regeneration).

## Recover settings

**If autosave is paused, check the current text and save a new project with `Ctrl+Shift+S` before closing.** A restored backup may lack recent edits.

1. Close the app. Copy `user_settings.json` and any existing backups from the application folder to a separate folder. `user_settings.json.bak` is the previous save. `user_settings.recovery-*.json` preserves a copy of the unreadable original.
2. If the app reports a **newer settings version**, keep the original intact and open it with a compatible version of the app. The older app skips automatic fallback to the previous save in this case.
3. For damaged settings, rename the original to an unused name such as `user_settings.damaged.bak`. If `user_settings.json.bak` is valid, copy it to `user_settings.json`. If no usable backup exists, start without the settings file to restore defaults.
4. Reopen the app. Check that the recovery warning is gone and use `Ctrl+O` to open your saved project. Press `Ctrl+S` to update the project file. Autosave only updates personal settings.

## Error log

If the launcher creates a log, the error dialog shows the full path to `TextExporter-*.log`. When reporting a problem, include the app version, Python version, runtime exit code and error text. Redact usernames and private paths.
