# 설치와 문제 해결

[빠른 시작](../README.md) · [사용 설명서](user-guide.md) · [English](troubleshooting.en.md)

| 상황 | 확인할 내용 |
| --- | --- |
| 처음 설치하거나 실행 창이 뜨지 않음 | [설치와 첫 실행](#설치와-첫-실행) |
| 새 버전으로 작업을 옮기려 함 | [업데이트](#업데이트) |
| Python을 찾지 못하거나 Microsoft Store가 열림 | [Python 경로](#python-경로) |
| Pillow 설치 실패, 버전 충돌, 글꼴·PNG 모듈 오류 | [실행 환경 검사](#실행-환경-검사) · [가상환경](#가상환경) |
| 이미 실행 중이거나 파일을 저장할 수 없음 | [폴더와 권한](#폴더와-권한) |
| 개인 설정을 읽지 못하거나 자동 저장이 중지됨 | [설정 복구](#설정-복구) |

## 설치와 첫 실행

1. [Windows용 Python](https://www.python.org/downloads/windows/)을 설치합니다. 앱은 Python 3.10 이상과 Pillow 10 또는 11을 사용합니다. 처음 설치한다면 배포 검사에 사용한 Python 3.13을 권장합니다. Python 설치 관리자를 사용하는 경우 PowerShell에서 `py install 3.13`으로 설치할 수 있습니다.
2. [GitHub 릴리스](https://github.com/rniman/TextExporter/releases/latest)의 **Assets**에서 이름이 `-windows.zip`으로 끝나는 파일을 받습니다. 같은 이름 뒤에 `.sha256`이 붙은 파일은 무결성 확인용입니다.
3. ZIP 전체를 문서 폴더처럼 쓰기 가능한 새 위치에 풉니다. `run.bat`, `launcher.ps1`, `requirements.txt`와 `fonts`가 함께 보이는 폴더가 프로그램 폴더입니다.
4. `run.bat`을 더블 클릭합니다. Pillow가 없으면 첫 실행 때 인터넷으로 설치합니다. 다른 프로젝트와 Python을 공유한다면 먼저 [가상환경](#가상환경)을 준비하세요.
5. 예제 3행이 보이면 `F5`로 미리 보고 `Ctrl+Enter`로 생성합니다. 기본 출력은 `output\atlas_0.png`와 `output\atlas.json`입니다. `output\example`에는 미리 만들어 둔 예제가 있습니다.

아래 명령은 프로그램 폴더에서 실행합니다. 파일 탐색기 주소 표시줄에 `powershell`을 입력하고 Enter를 누르면 해당 폴더에서 PowerShell이 열립니다.

## 업데이트

1. 기존 앱에서 `Ctrl+Shift+S`로 현재 작업을 설치 폴더 밖에 `.textatlas.json` 사본으로 저장한 뒤 앱을 닫습니다. 이전 폴더와 출력물은 확인이 끝날 때까지 보관하세요.
2. 새 버전은 별도 폴더에 풉니다. 추가한 글꼴이 있다면 새 앱의 **추가** 버튼으로 등록합니다. 프로젝트에는 글꼴 파일명만 저장됩니다.
3. `Ctrl+O`로 사본을 엽니다. **출력 폴더가 이전 경로일 수 있습니다.** 빈 폴더로 바꾼 뒤 `F5`로 글꼴과 문장을 확인하고 `Ctrl+Enter`로 생성합니다.
4. 결과를 확인한 뒤 `Ctrl+S`로 사본에 새 경로를 저장합니다. 프로젝트를 저장하면 형식 3이 적용됩니다. 이전 버전으로 돌아갈 때는 원본 프로젝트를 사용하세요.

테마와 개인 프리셋은 `user_settings.json`에 따로 저장됩니다. 새 폴더에서 필요하면 이전 설정을 참고해 다시 지정하세요.

## Python 경로

런처는 PATH에서 첫 번째로 찾은 `python.exe`를 사용합니다. `py`만 실행되는 경우에도 아래 세 명령을 확인하세요.

```powershell
Get-Command python.exe -CommandType Application -All | Select-Object -ExpandProperty Source
python.exe --version
python.exe -m pip --version
```

- 경로가 없거나 Store가 열리면 [Windows용 Python 안내](https://docs.python.org/3/using/windows.html#troubleshooting)에 따라 **앱 실행 별칭 관리**에서 Python 연결을 확인하세요. 일반 설치 프로그램을 사용했다면 Windows에서 **계정의 환경 변수 편집**을 열어 사용자 변수의 **Path**에 `python.exe`가 있는 폴더를 추가합니다. 기존 항목은 유지하고 새 PowerShell에서 다시 검사합니다.
- 여러 경로가 나오면 첫 경로와 버전을 확인합니다. 다른 Python을 써야 한다면 아래 가상환경 생성 명령의 `python.exe`를 원하는 실행 파일의 전체 경로로 바꾸세요. 공백이 있는 경로는 `& "C:\Python 경로\python.exe" -m venv .venv`처럼 호출합니다.
- `pip`만 없으면 설치에 사용한 Python의 구성 요소를 확인하거나 아래 가상환경을 만드세요.

## 실행 환경 검사

```powershell
python.exe .\check_runtime.py
$LASTEXITCODE
```

| 종료 코드 | 의미와 조치 |
| --- | --- |
| `0` | 필요한 모듈을 불러왔습니다. `.\run.bat`으로 실행합니다. |
| `10` | Python이 3.10 미만입니다. [실행 경로](#python-경로)를 확인합니다. |
| `11` | Pillow가 없습니다. 인터넷 연결과 pip를 확인하고 `python.exe -m pip install -r .\requirements.txt`를 실행한 뒤 다시 검사합니다. |
| `12` | 설치된 Pillow 버전이 지원 범위를 벗어났습니다. 런처는 해당 버전을 유지합니다. [가상환경](#가상환경)을 사용하세요. |
| `13` | 글꼴 또는 PNG 처리에 필요한 FreeType이나 zlib를 쓸 수 없습니다. 새 가상환경에 Pillow를 설치합니다. |

`No matching distribution`이 표시되면 사용 중인 Python 버전과 설치 가능한 Pillow 버전을 확인하세요. 다른 오류나 예외가 나오면 [오류 기록](#오류-기록)을 확인합니다.

## 가상환경

이 앱 전용 [가상환경](https://docs.python.org/3/library/venv.html)을 만듭니다. `.venv`가 없는 새 프로그램 폴더에서 다음 명령을 한 줄씩 실행하고, 오류가 나면 해당 단계에서 멈추세요.

```powershell
python.exe -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r .\requirements.txt
.\.venv\Scripts\python.exe .\check_runtime.py
$LASTEXITCODE
```

결과가 `0`이면 다음 명령으로 시작합니다. **다음 실행 때도 이 명령을 사용하세요.** 탐색기에서 `run.bat`만 더블 클릭하면 별도 PowerShell에서 만든 가상환경이 적용되지 않습니다.

```powershell
cmd.exe /d /c "call .venv\Scripts\activate.bat && run.bat"
```

## 폴더와 권한

- **이미 실행 중**이라는 안내가 나오면 기존 창으로 돌아가세요. 빈 `user_settings.json.lock` 파일은 종료 후에도 남습니다. 파일을 삭제할 필요는 없습니다.
- **시작 또는 자동 저장 실패** 시 편집 중이라면 먼저 `Ctrl+Shift+S`로 쓰기 가능한 곳에 사본을 저장합니다. 앱을 닫고 프로그램 폴더의 쓰기 권한과 여유 공간을 확인합니다. 필요하면 ZIP을 사용자 문서 폴더에 새로 풉니다.
- **PNG 또는 JSON 생성 실패** 시 출력 파일을 사용 중인 프로그램을 닫고 빈 출력 폴더에서 다시 시도하세요. 복구 오류가 표시되면 안내된 `.text-exporter-backup-*` 폴더를 보존하고 [출력 복구 절차](user-guide.md#안전한-재생성)를 확인합니다.

## 설정 복구

**자동 저장이 중지됐다면 앱을 닫기 전에** 현재 문장을 확인하고 `Ctrl+Shift+S`로 새 프로젝트 파일을 저장하세요. 복원된 직전 저장본에는 최근 편집이 빠질 수 있습니다.

1. 앱을 닫고 프로그램 폴더의 `user_settings.json`과 발견되는 백업 파일을 별도 폴더에 복사합니다. `user_settings.json.bak`은 직전 저장본이고 `user_settings.recovery-*.json`은 읽지 못한 원본의 보존 사본입니다.
2. **더 높은 버전의 설정**이라는 안내를 받았다면 원본을 그대로 두고 호환되는 최신 앱에서 확인하세요. 이 경우 앱은 이전 백업을 자동으로 불러오지 않습니다.
3. 설정이 손상됐다면 원본을 `user_settings.damaged.bak` 등 기존 파일과 겹치지 않는 이름으로 바꿉니다. 정상인 `user_settings.json.bak`이 있으면 그 사본을 `user_settings.json`으로 저장합니다. 사용할 수 있는 백업이 없으면 설정 파일 없이 시작해 기본값으로 돌아갑니다.
4. 다시 실행해 복구 경고가 사라졌는지 확인하고 `Ctrl+O`로 보관한 프로젝트를 엽니다. 자동 저장은 프로젝트 파일을 갱신하지 않으므로 프로젝트 변경은 `Ctrl+S`로 저장합니다.

## 오류 기록

런처가 오류 기록을 만들면 오류 창에 `TextExporter-*.log`의 전체 경로가 표시됩니다. 문제를 공유할 때는 앱 버전, Python 버전, 검사 종료 코드와 오류 문구를 함께 적고 사용자 이름과 개인 경로는 가리세요.
