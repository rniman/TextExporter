# Windows 배포 가이드

`scripts/build_release.py`는 현재 Git 커밋(`HEAD`)에서 실행에 필요한 파일을 읽어 Windows용 ZIP을 만듭니다. ZIP에는 Python과 Pillow가 포함되지 않습니다. 사용자는 쓰기 가능한 폴더에 전체 압축을 풀고 `run.bat`을 실행합니다.

## 빌드 전 확인

- [개발 가이드](docs/development.md)에 따라 작업 중인 변경을 테스트합니다. 사용 설명서([한국어](docs/user-guide.md) · [English](docs/user-guide.en.md))와 문제 해결 안내([한국어](docs/troubleshooting.md) · [English](docs/troubleshooting.en.md))는 ZIP에 포함하고 개발·배포 문서는 저장소에만 둡니다.
- Windows PowerShell 5.1, Git, Python 3.10 이상과 Pillow 10 또는 11을 준비합니다. Python은 `python` 명령으로 실행할 수 있어야 합니다.
- [VERSION](VERSION), [변경 이력](CHANGELOG.md), 두 README와 [예제](output/example/atlas.json)의 버전을 맞춥니다. 예제는 기본 설정과 [기본 문장](sample_texts.json)을 사용해 **빈 폴더**에 생성한 후 PNG와 JSON을 함께 갱신합니다.
- DX12 연동 가이드([한국어](docs/dx12-integration.md) · [English](docs/dx12-integration.en.md))와 [C++ 소스](examples/atlas_dx12.cpp)를 ZIP에 포함합니다. 출력이나 예제가 바뀌면 [연동 검사](docs/development.md)를 실행하고 두 가이드의 JSON 발췌와 콘솔 결과를 확인합니다. 빌드한 실행 파일과 테스트는 배포하지 않습니다.
- 실행 파일이나 문서, 폰트를 추가했다면 [배포 파일 목록](scripts/build_release.py)의 `FILES`와 `TESTS`를 확인합니다. 폰트에는 해당 라이선스 파일을 함께 넣습니다.
- 소스 변경 사항을 검토하고 배포할 커밋에서 실행합니다. 스크립트는 작업 폴더의 수정본과 Git에 추가하지 않은 파일을 배포 원본으로 읽지 않습니다. 병합으로 커밋이 바뀌면 다시 빌드합니다.

## 빌드와 자동 검사

저장소 루트의 PowerShell에서 실행합니다.

```powershell
git log -1 --oneline
python -m unittest tests.test_build_release -v
if ($LASTEXITCODE) { throw '패키징 테스트 실패' }
python scripts/build_release.py
if ($LASTEXITCODE) { throw '배포 빌드 실패' }
```

1. 빌드 시점의 커밋과 `VERSION`을 읽고 배포 목록에 명시된 파일을 모읍니다. 한·영 시작 안내와 커밋 ID가 담긴 `START_HERE.txt`를 추가합니다.
2. ZIP의 경로와 파일 내용을 대조한 뒤 한글과 공백이 포함된 임시 폴더에 풉니다. 같은 커밋의 앱 테스트를 이 사본의 `tests/`에만 추가해 Python과 Windows PowerShell 검사를 실행합니다.
3. 검사를 통과하면 `dist/TextExporter-v<버전>-windows.zip`과 같은 이름의 `.zip.sha256`을 생성합니다. 같은 버전은 같은 파일명으로 교체됩니다. 검사 실패 시 기존 결과물이 남아 있을 수 있으므로 명령의 종료 코드를 확인합니다.

ZIP과 체크섬을 교체하기 전에 기존 두 파일을 백업합니다. 교체가 실패하면 이전 상태로 복원합니다. 복원까지 실패하면 오류에 표시된 `dist/.release-backup-*` 폴더에서 이전 파일을 확인하세요. 배포 전에는 반드시 같은 빌드의 ZIP과 체크섬이 일치하는지 확인합니다.

## 최종 확인

```powershell
$version = (Get-Content -LiteralPath VERSION -Raw).Trim()
$zip = "dist\TextExporter-v$version-windows.zip"
$expected = (Get-Content -LiteralPath "$zip.sha256" -Raw).Split(' ')[0]
if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $expected) {
    throw 'ZIP 체크섬 불일치'
}
```

- 새 폴더에 전체 압축을 풀고 `START_HERE.txt`의 커밋 ID를 `git rev-parse HEAD`와 비교합니다.
- 앱의 **? 도움말**에서 **사용 설명서**, **README 열기**, **변경 이력**, **문제 해결**을 눌러 압축을 푼 폴더의 문서가 열리는지 확인합니다.
- 설치 방법이나 지원 버전이 바뀌면 새 폴더에서 [가상환경 실행 절차](docs/troubleshooting.md#가상환경)를 따라 실행 환경 검사 결과가 `0`인지 확인하고 같은 명령으로 앱을 다시 실행합니다.
- `run.bat`을 실행해 제목의 버전, 기본 글꼴과 예제 3행을 확인합니다. `F5`로 미리보기를 열고 `Ctrl+Enter`로 PNG와 JSON을 생성합니다. 다시 실행해 이전 작업이 복원되는지 확인합니다.
- 배포에는 검증한 ZIP 원본과 체크섬을 사용합니다. 테스트한 폴더에는 개인 설정과 생성 결과가 생기므로 다시 압축하지 않습니다.
- 이 스크립트는 로컬 파일만 만듭니다. 태그 작성과 릴리스 게시는 별도 작업입니다.
