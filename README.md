# DX12 Text Atlas Exporter

한국어 · [English](README.en.md)

게임 메뉴나 대화창에 쓸 고정 문장을 **투명 PNG 아틀라스**와 **DX12용 UV 좌표가 담긴 JSON**으로 내보내는 Windows 도구입니다. 게임에서는 문장 ID로 텍스처 페이지와 표시 영역을 찾습니다.

**[v1.0.1 Windows 다운로드](https://github.com/rniman/TextExporter/releases/tag/v1.0.1)** · [설치와 문제 해결](docs/troubleshooting.md) · [사용 설명서](docs/user-guide.md) · [변경 이력](CHANGELOG.md)

![미리보기에서 환경 설정 문장의 UV 경계와 패딩을 확인하는 모습](docs/screenshots/preview.png)

## 빠른 시작

Windows에서 `python` 명령으로 [Python 3.10 이상](docs/troubleshooting.md#설치와-첫-실행)을 실행할 수 있어야 합니다. Pillow 10 또는 11이 필요하며, 설치되어 있지 않으면 첫 실행 시 인터넷으로 설치합니다.

1. 릴리스의 **Assets**에서 `TextExporter-v1.0.1-windows.zip`을 받고 쓰기 가능한 새 폴더에 모두 풉니다.
2. `run.bat`을 더블 클릭합니다. 처음에는 [예제 문장](sample_texts.json) 3개가 열립니다.
3. 두 번째 행 `menu_options`를 선택하고 `F5`를 누르면 미리보기에서 **환경 설정**이 고정됩니다.
4. `Ctrl+Enter`를 눌러 생성합니다. 완료 창에서 출력 폴더를 열어 아래 두 파일을 확인하세요.

| 기본 출력 | 용도 |
| --- | --- |
| [`output/atlas_0.png` 예제](output/example/atlas_0.png) | 세 문장을 한 장에 배치한 1024 × 64 투명 텍스처 |
| [`output/atlas.json` 예제](output/example/atlas.json) | ID별 텍스처 페이지, UV 좌표와 표시 크기 |

편집한 문장과 옵션은 `Ctrl+S`로 프로젝트에 저장하세요. [업데이트할 때](docs/troubleshooting.md#업데이트)는 사본을 열고 이전 출력물을 덮어쓰지 않도록 경로를 확인하세요.

## 내 문장으로 만들기

| 작업 | 사용 설명서 |
| --- | --- |
| 엑셀에서 여러 문장을 붙여넣거나 TXT·JSON 가져오기 | [문장 입력과 단축키](docs/user-guide.md#문장-입력) |
| 글꼴을 추가하고 문장이 잘리지 않도록 영역 조절 | [폰트 관리](docs/user-guide.md#폰트-관리) · [크기와 배치](docs/user-guide.md#크기와-배치) |
| 페이지를 검색하고 UV 경계와 패딩 확인 | [미리보기와 검사](docs/user-guide.md#미리보기와-검사) |
| 알파 방식과 밉맵 설정 | [렌더링 품질](docs/user-guide.md#렌더링-품질) |
| 게임에서 ID로 문장 그리기 | [DX12 연동 가이드](docs/dx12-integration.md) · [C++ 예제](examples/atlas_dx12.cpp) |
| 이전 작업을 열거나 손상된 설정 복구 | [설정과 프로젝트](docs/user-guide.md#설정-프로젝트와-도움말) |

소스에서 실행하거나 테스트하려면 [GitHub 개발 가이드](https://github.com/rniman/TextExporter/blob/main/docs/development.md)를 참고하세요.

## 라이선스

Python과 Pillow는 배포 ZIP에 포함되지 않으며 각각의 라이선스를 따릅니다.

코드와 문서는 [MIT 라이선스](LICENSE)를 따릅니다. 기본 글꼴에는 각각 SIL Open Font License 1.1이 적용됩니다. 글꼴을 재배포할 때는 해당 저작권 및 라이선스 파일을 함께 포함하세요.

[Noto Sans KR](fonts/NotoSansKR-OFL.txt) · [Gowun Batang](fonts/GowunBatang-OFL.txt) · [Black Han Sans](fonts/BlackHanSans-OFL.txt)
