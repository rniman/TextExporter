# 개발 가이드

[README](../README.md) · [English](development.en.md) · [배포 절차](../RELEASING.md)

Windows에서 Git으로 내려받은 저장소를 기준으로 설명합니다. 배포 ZIP에는 실행 파일과 예제, [사용 설명서](user-guide.md)가 포함됩니다. 테스트, 빌드 스크립트와 개발 문서는 저장소에서만 관리합니다.

## 소스에서 실행하기

저장소 루트에서 Windows PowerShell 5.1을 열고 Python 3.10 이상과 Pillow 10 또는 11을 사용합니다. 런처가 실행 환경을 확인하면 WinForms 편집기가 열립니다. 편집기는 검사, 미리보기와 생성 작업을 `atlas_cli.py`로 전달합니다.

```powershell
python -m pip install -r requirements.txt
powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File .\launcher.ps1
```

## 작업 중인 변경 확인

Python 테스트를 실행한 뒤 PowerShell 테스트를 각각 새 프로세스에서 실행합니다. 검사에 실패하면 해당 단계에서 중단합니다.

```powershell
python -m unittest discover -v
if ($LASTEXITCODE) { throw 'Python tests failed' }
foreach ($test in (Get-ChildItem -LiteralPath .\tests -Filter 'test_*.ps1' -File)) {
    powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File $test.FullName
    if ($LASTEXITCODE) { throw $test.Name }
}
```

문서를 수정할 때 한·영 설명과 예제 JSON을 함께 확인하세요. 앱의 **? 도움말**에서 한국어 사용 설명서를 엽니다. 배포에 필요한 파일은 [`scripts/build_release.py`](../scripts/build_release.py)의 `FILES`에, 압축 해제 후 실행할 테스트는 `TESTS`에 등록합니다. 빌드는 `HEAD`에서 파일을 읽으므로 변경을 커밋한 뒤 [배포 절차](../RELEASING.md)에 따라 ZIP을 검증하세요.

## 선택 검사 · DX12 연동

저장소 루트에서 [C++ 예제를 빌드](dx12-integration.md#예제-실행)하고 아래 명령을 실행하세요. 기본 예제와 여러 페이지, 두 알파 방식, 1×·2× 배율에서 WARP로 그린 채널 합계를 Pillow로 추출한 영역과 비교합니다. 없는 ID와 잘못된 밉맵 파일도 검사합니다. 이 검사에만 예제 실행 파일이 필요합니다.

```powershell
python -m unittest -v tests.dx12_integration
```

## 저장소 구성

앱과 CLI는 기존 경로에서 실행합니다. 외부 Python 스크립트에서도 계속 `import atlas_generator`를 사용할 수 있습니다. 앱을 옮길 때는 `src/` 폴더 전체를 함께 복사하세요. 설정, 폰트와 기본 출력 폴더는 프로그램 루트에 유지됩니다.

```text
run.bat                             Windows 시작 파일
launcher.ps1                        실행 환경 검사, 의존성 설치와 오류 안내
check_runtime.py                    Python과 Pillow 호환성 검사
requirements.txt                    Python 의존성
TextExporter.ps1                    Windows GUI
atlas_cli.py                        GUI가 호출하는 CLI
atlas_generator.py                  외부 스크립트용 Python API
VERSION                             앱과 생성기가 공유하는 버전 번호
sample_texts.json                   예제 문장 3개
fonts/                              기본 및 사용자 폰트
output/example/                     기본 출력 예제

src/ui/help_topics.json             GUI 도움말 본문
src/ui/help_window.ps1              도움말 창과 문서 연결
src/ui/ui_layout.ps1                GUI 레이아웃
src/ui/ui_theme.ps1                 밝은 테마와 어두운 테마
src/ui/workspace_settings.ps1       개인 설정 프리셋과 테마 선택

src/editor/editor_actions.ps1       편집 기록, 복제, 검색, 붙여넣기와 단축키
src/editor/editor_diagnostics.ps1   입력·렌더링 검사 결과와 수정 위치 이동
src/editor/EditorGrid.cs            행 검사, 중복 ID 추적과 필터
src/editor/project_actions.ps1      프로젝트 저장과 수정 표시
src/editor/Spreadsheet.cs           엑셀 범위 해석

src/atlas/atlas_preview.ps1         미리보기 창과 문장 정보
src/atlas/atlas_tasks.ps1           비동기 검사, 미리보기와 생성
src/atlas/generator.py              검사, 배치와 이미지 생성 엔진
src/atlas/PreviewCanvas.cs          확대·축소, 좌표 변환과 안내선 표시

CHANGELOG.md                        배포 버전별 변경 이력
LICENSE                             프로젝트 MIT 라이선스
README.en.md                        영어 시작 안내
README.md                           한국어 시작 안내
RELEASING.md                        배포 담당자용 절차
docs/dx12-integration*.md           DX12 연동 가이드
docs/screenshots/                   편집기와 미리보기 화면
docs/troubleshooting*.md            설치, 업데이트 및 문제 해결 안내
docs/user-guide*.md                 배포 ZIP에 포함하는 사용 설명서
examples/atlas_dx12.cpp             D3D12 WARP 렌더링 예제
```

### 빌드 및 테스트 파일

```text
scripts/build_release.py         커밋 기준 ZIP 생성 및 압축 해제본 검증
tests/dx12_integration.py        저장소 전용 렌더링 검사
tests/test_atlas_diagnostics.py  ID, 행 번호, 설정 및 밉맵 검사 테스트
tests/test_atlas_recovery.py     출력 충돌과 복구 테스트
tests/test_atlas_tasks.ps1       Python CLI 연동 테스트
tests/test_build_release.py      패키징, 체크섬 및 복원 검사
tests/test_editor.ps1            문장 편집 및 가져오기 테스트
tests/test_launcher.ps1          시작 및 설치 흐름 테스트
tests/test_preview.ps1           미리보기 표시 및 조작 테스트
tests/test_productivity.ps1      저장, 편집 기록, 붙여넣기와 대량 편집 테스트
tests/test_release.py            배포 버전, 예제와 문서 일치 검사
tests/test_settings.ps1          설정 보존과 복구 테스트
tests/test_workspace.ps1         프리셋과 테마 테스트
```

배포용 단일 EXE가 필요하면 별도의 패키징 과정이 필요합니다. 현재 구성은 소스 수정과 문제 확인이 쉬운 BAT 실행 방식을 사용합니다.

## GitHub 공개 범위

`.gitignore`는 개인 설정, 개인 프로젝트, 추가 폰트, 캐시, 일반 생성물과 복구 백업을 제외합니다. `fonts` 폴더는 기본 폰트 3종과 각 라이선스 파일만 허용하고, `output` 폴더는 공식 예제 `example/atlas.json`, `example/atlas_0.png`만 허용합니다. 로컬에 추가한 파일은 그대로 보관됩니다.

GitHub에 게시할 때는 Git으로 커밋한 파일을 사용하세요. 탐색기에서 폴더 전체를 압축하거나 웹에 직접 업로드하면 `.gitignore`가 적용되지 않습니다. `git add -f`로 제외된 파일을 강제로 추가하지 마세요.
