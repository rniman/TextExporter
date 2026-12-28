# DX12에 텍스트 아틀라스 연결하기

[빠른 시작](../README.md) · [사용 설명서](user-guide.md) · [English](dx12-integration.en.md) · [C++ 예제](../examples/atlas_dx12.cpp)

게임에서 `menu_options`를 그리려면 `atlas.json`에서 이 ID의 페이지와 UV를 찾고 화면에 140 × 33 크기의 사각형을 그립니다. 아래 예제는 [기본 PNG](../output/example/atlas_0.png)와 [JSON](../output/example/atlas.json)을 읽어 이 과정을 직접 실행합니다.

## 예제 실행

Windows에서 C++20을 지원하는 MSVC, Windows SDK와 C++/WinRT 헤더가 필요합니다. Visual Studio의 **C++를 사용한 데스크톱 개발** 구성과 **x64 개발자 PowerShell**을 사용합니다. 이 도구는 예제 빌드에만 필요합니다.

`examples\atlas_dx12.cpp`와 `output\example`이 있는 루트 폴더에서 실행하세요. 최초 공개한 v1.0.0 ZIP을 사용 중이면 예제 소스와 이 문서는 저장소에서 받으세요.

```powershell
New-Item -ItemType Directory -Force -Path .\build\dx12 | Out-Null
cl.exe /nologo /std:c++20 /EHsc /utf-8 /W4 /O2 /Fo:build\dx12\atlas_dx12.obj /Fe:build\dx12\atlas_dx12.exe examples\atlas_dx12.cpp
if ($LASTEXITCODE) { throw 'Build failed' }
.\build\dx12\atlas_dx12.exe .\output\example\atlas.json menu_options
```

```text
page=0 mips=1 size=140x33 rgba_sum=146481,146481,146481,146481
```

[WARP](https://learn.microsoft.com/en-us/windows/win32/api/dxgi1_4/nf-dxgi1_4-idxgifactory4-enumwarpadapter)로 투명한 검정 배경에 한 문장을 그린 뒤 채널별 픽셀 합을 콘솔에 출력합니다. 화면이나 결과 파일을 만들지 않습니다. `rgba_sum`은 왼쪽부터 빨강, 초록, 파랑, 알파 순서입니다. 기본 예제는 흰 글자여서 네 합계가 같습니다. 다른 문장을 시험할 때는 마지막 두 인자를 내보낸 JSON 경로와 정확한 ID로 바꾸세요.

## ID에서 화면 좌표까지

다음은 `atlas.json`의 일부입니다. 전체 파일에는 밉맵 목록과 렌더링 설정도 있습니다.

```json
{
  "textures": [
    {"index": 0, "file": "atlas_0.png", "width": 1024, "height": 64, "mip_levels": 1}
  ],
  "sprites": {
    "menu_options": {
      "texture_index": 0,
      "x": 158, "y": 6, "width": 140, "height": 33,
      "uv": [0.154296875, 0.09375, 0.291015625, 0.609375],
      "logical_width": 140.0, "logical_height": 33.0
    }
  }
}
```

1. `generator.format_version`으로 출력 형식을 확인합니다. 예제는 형식 `1`을 읽습니다. `generator.version`은 앱 버전입니다.
2. `sprites[id]`의 `texture_index`로 `textures` 배열에서 페이지를 선택합니다. 미리보기의 1페이지는 인덱스 `0`입니다. 단수 `texture`는 첫 페이지만 담습니다. 각 PNG 경로는 JSON이 있는 폴더 기준입니다.
3. `uv`는 왼쪽 위와 오른쪽 아래를 잇는 `[u0, v0, u1, v1]`입니다. 원점은 왼쪽 위이며 아래로 갈수록 V가 증가합니다. 예제에서 `u0 = 158 / 1024`, `v0 = 6 / 64`, `u1 = (158 + 140) / 1024`, `v1 = (6 + 33) / 64`입니다. 폭 자동 맞춤을 쓰면 실제 페이지 폭이 바뀌므로 JSON의 UV를 그대로 사용하세요.
4. 화면에서 왼쪽 위가 `(40, 20)`이고 UI 배율이 1이면 오른쪽 아래는 `(40 + 140, 20 + 33) = (180, 53)`입니다. 표시 크기는 `logical_width`와 `logical_height`에 게임의 UI 배율을 곱합니다. `render_scale`은 이미 반영되어 있습니다. 예제는 출력 버퍼 크기를 정할 때만 소수점 아래를 반올림하고 최소 1픽셀로 제한합니다.

`x, y, width, height`는 패딩을 제외한 텍스처 픽셀 영역입니다. 고정 크기에서 `content_*`는 그 안의 실제 글자 영역입니다. 정렬과 여백을 유지하려면 스프라이트 전체 UV를 사용하세요.

## 페이지와 밉맵 업로드

[예제 소스](../examples/atlas_dx12.cpp)의 `loadSprite`와 `uploadPage`는 요청한 문장의 페이지 하나만 올립니다. 게임에서는 페이지별 텍스처와 SRV를 재사용하고 페이지가 달라질 때 해당 SRV를 바인딩하세요. 페이지별 높이는 다를 수 있습니다.

1. 페이지의 `width`, `height`, `mip_levels`로 `DXGI_FORMAT_R8G8B8A8_UNORM`인 2D 텍스처를 만들고 `COPY_DEST`에서 시작합니다. 각 `mips[i].file`을 RGBA8로 읽습니다. 레벨 0은 원본이며, 밉맵이 꺼져 있으면 이 항목만 있습니다. WIC에서는 `GUID_WICPixelFormat32bppRGBA`로 읽어 채널 순서와 저장된 알파 방식을 유지합니다.
2. [GetCopyableFootprints](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12device-getcopyablefootprints)로 업로드 버퍼 크기와 각 레벨의 `Offset`, `RowPitch`를 얻습니다. 한 행에서 복사할 바이트 수는 해당 레벨의 `width × 4`이고 다음 행까지의 간격은 `RowPitch`입니다.
3. [CopyTextureRegion](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12graphicscommandlist-copytextureregion)으로 각 레벨을 같은 텍스처에 복사합니다. 예제처럼 배열 크기와 평면 수가 모두 1이면 대상 서브리소스 인덱스는 `level`과 같습니다. 전체 복사 후 [ResourceBarrier](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12graphicscommandlist-resourcebarrier)로 모든 레벨을 `PIXEL_SHADER_RESOURCE`로 전환합니다.
4. [SRV](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12device-createshaderresourceview)가 모든 레벨을 포함하도록 설정합니다. 예제는 선형 필터와 `CLAMP`를 사용하고 `MaxLOD`를 `mip_levels - 1`로 둡니다. `CLAMP`는 페이지 경계에만 적용됩니다. 축소할 때 이웃 글자가 섞이면 패딩을 늘리거나 사용 가능한 밉 단계를 줄여 보세요.

## 셰이더와 알파 블렌딩

`compileShader`의 정점 셰이더는 사각형 네 모서리의 `(0, 0)`부터 `(1, 1)`까지의 값을 `lerp(uv.xy, uv.zw, corner)`로 변환합니다. 픽셀 셰이더는 샘플 값을 그대로 반환합니다. `makePipeline`에서 `rendering.alpha_mode`에 따라 [블렌드 상태](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/ns-d3d12-d3d12_render_target_blend_desc)를 고릅니다.

| `alpha_mode` | `SrcBlend` | `DestBlend` |
| --- | --- | --- |
| `straight` | `D3D12_BLEND_SRC_ALPHA` | `D3D12_BLEND_INV_SRC_ALPHA` |
| `premultiplied` | `D3D12_BLEND_ONE` | `D3D12_BLEND_INV_SRC_ALPHA` |

두 방식 모두 `SrcBlendAlpha = ONE`, `DestBlendAlpha = INV_SRC_ALPHA`이고 색상과 알파 연산은 `ADD`입니다. `premultiplied`의 RGB에는 알파가 이미 곱해져 있습니다. 디코더나 셰이더에서 한 번 더 곱하면 가장자리가 어두워집니다. 예제는 색 공간 변환 없이 UNORM 값을 사용합니다.

## 제출과 확인

예제는 하나의 직접 큐에서 업로드, 그리기, 읽기 복사를 순서대로 실행합니다. 그린 뒤 대상 텍스처를 `RENDER_TARGET`에서 `COPY_SOURCE`로 전환합니다. [큐에 펜스 신호를 넣고](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12commandqueue-signal) [완료를 기다린 뒤](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12fence-seteventoncompletion) 읽기 버퍼를 매핑합니다.

게임에서는 업로드 메모리를 복사 완료까지, 텍스처와 디스크립터를 마지막 GPU 사용 완료까지 보관하세요. 예제의 동기 대기는 한 번의 결과 확인용입니다. 프레임마다 실행하면 CPU가 GPU 완료를 기다리게 됩니다.

- 다른 문장이 나오면 ID의 대소문자, 바인딩한 페이지와 UV 순서를 확인하세요.
- 문장이 너무 크면 픽셀 크기 대신 논리 크기를 사용했는지 확인하세요.
- PNG를 읽지 못하면 같은 생성 작업의 JSON과 모든 밉맵 PNG가 한 폴더에 있는지 확인하세요.
