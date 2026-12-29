# 변경 이력 · Changelog

## 1.0.1

### 한국어

- **도움말** — 앱에서 사용 설명서와 문제 해결 안내를 바로 열 수 있습니다. 한·영 README는 빠른 시작을 중심으로 정리했습니다.
- **DX12 연동** — 배포 ZIP에 한·영 연동 가이드와 C++20 예제를 추가했습니다. 예제는 WARP로 아틀라스를 렌더링하고 결과를 확인합니다.
- **폴더 구성** — 앱 내부 코드를 `src/`에 정리했습니다. 기존 실행 명령과 Python 공개 API는 유지됩니다. 프로젝트 형식은 3, 출력 형식은 1로 유지됩니다.

업데이트할 때는 기존 작업을 사본으로 저장하고 새 폴더에 ZIP 전체를 푸세요. [업데이트 안내](docs/troubleshooting.md#업데이트)에서 글꼴과 출력 경로 확인 방법을 볼 수 있습니다.

### English

- **Help** — Open the user guide and troubleshooting instructions from the editor. Both READMEs now focus on getting started.
- **DX12 integration** — The ZIP includes Korean and English guides and a C++20 sample that renders an atlas with WARP and checks the result.
- **Folder layout** — Application internals now live in `src/`. Launch commands and the public Python API are unchanged. The project format remains at version 3 and the output format at version 1.

Save a copy of your work and extract the full ZIP into a new folder. See the [upgrade instructions](docs/troubleshooting.en.md#upgrade) to check fonts and output paths.

## 1.0.0

### 한국어

첫 정식 버전입니다. Windows에서 Python 3.10 이상과 Pillow 10 또는 11을 사용합니다.

- **시작과 복구** — 실행 전에 Python과 Pillow를 검사합니다. 설정을 읽지 못하면 원본을 보호하고 직전 저장본에서 복구를 시도합니다. 자동 저장이 중지된 경우 작업을 프로젝트로 저장하세요.
- **자동 저장 보호** — 같은 폴더에서는 편집기를 하나만 실행해 다른 창이 이전 작업과 백업을 덮어쓰는 문제를 방지합니다.
- **문장 편집** — 검색, 오류 필터, 여러 셀 붙여넣기와 실행 취소·다시 실행을 지원합니다. 검사 결과를 선택하면 해당 셀이나 설정으로 이동합니다.
- **밉맵** — Premultiplied Alpha 방식으로 생성한 모든 밉맵 단계에서 RGB 채널 값이 알파 값을 넘지 않도록 보정합니다.
- **미리보기** — 페이지를 넘나들며 문장을 검색하고 확대하거나 UV와 패딩을 확인합니다. 고정한 문장의 ID·UV를 복사하거나 편집 표로 돌아갈 수 있습니다.
- **출력 보호** — 이전 생성 기록과 일치하는 파일만 자동 교체·정리합니다. 구버전 출력과 이름이 겹치면 교체 전에 확인하고 승인한 원본은 백업합니다.
- **글자색** — `#RRGGBB`와 `#RRGGBBAA`를 지원합니다. 색상 이름과 축약 코드를 사용한 프로젝트는 생성 전에 값을 수정하세요.

프로젝트는 저장할 때 형식 3을 사용합니다. 이전 앱에서도 열어야 한다면 **다른 이름으로 저장**으로 사본을 만드세요. [기본 예제](output/example/atlas.json)의 `generator.version`은 앱 버전이고 `generator.format_version`은 출력 형식 버전입니다.

### English

This first stable release runs on Windows with Python 3.10 or later and Pillow 10 or 11.

- **Autosave protection** — Only one editor can run from each application folder to prevent a second window from overwriting your work and its backup.
- **Mipmaps** — Each premultiplied mip level keeps all RGB channel values at or below alpha.
- **Startup and recovery** — The launcher checks Python and Pillow. If settings cannot be read, the app preserves the original and tries the previous backup. Save your work as a project while autosave is paused.
- **Editing** — Search and filter errors, paste ranges, undo and redo edits, and jump from a diagnostic to its cell or setting.
- **Preview** — Search across pages, zoom in and inspect UVs and padding. Pin a sprite to copy its ID or UVs or return to its row.
- **Output protection** — Only files matching the previous generation record are replaced or removed automatically. When older outputs conflict, the app asks before replacing them and keeps the originals in a backup.
- **Text color** — Use `#RRGGBB` or `#RRGGBBAA`. Replace color names or shorthand values before generating an atlas.

Saving a project writes format 3. Use **Save As** to retain a copy for older apps. In the [bundled example](output/example/atlas.json), `generator.version` identifies the app release and `generator.format_version` identifies the output format.
