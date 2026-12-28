# Using a text atlas in DirectX 12

[Quick start](../README.en.md) · [User guide](user-guide.en.md) · [한국어](dx12-integration.md) · [C++ sample](../examples/atlas_dx12.cpp)

To draw `menu_options`, look up the ID in `atlas.json`, select its texture page and map its UV rectangle onto a 140 × 33 quad. The sample renders that label from the [bundled PNG](../output/example/atlas_0.png) and [JSON](../output/example/atlas.json).

## Run the sample

On Windows, use MSVC with C++20 support and a Windows SDK with C++/WinRT headers. Install **Desktop development with C++** in Visual Studio and open an **x64 Developer PowerShell**. These tools are only needed to build the sample.

Run the commands from the folder containing `examples\atlas_dx12.cpp` and `output\example`. If you have the original v1.0.0 ZIP, get the sample source and this guide from the repository.

```powershell
New-Item -ItemType Directory -Force -Path .\build\dx12 | Out-Null
cl.exe /nologo /std:c++20 /EHsc /utf-8 /W4 /O2 /Fo:build\dx12\atlas_dx12.obj /Fe:build\dx12\atlas_dx12.exe examples\atlas_dx12.cpp
if ($LASTEXITCODE) { throw 'Build failed' }
.\build\dx12\atlas_dx12.exe .\output\example\atlas.json menu_options
```

```text
page=0 mips=1 size=140x33 rgba_sum=146481,146481,146481,146481
```

The sample uses [WARP](https://learn.microsoft.com/en-us/windows/win32/api/dxgi1_4/nf-dxgi1_4-idxgifactory4-enumwarpadapter) to render one label over transparent black, then prints the sum of each channel. It runs offscreen and writes no files. The four `rgba_sum` values represent red, green, blue and alpha. They match for the bundled white text. To try your own export, change the last two arguments to your JSON path and the exact sprite ID.

## From ID to screen coordinates

This excerpt shows the fields needed to place the quad. Use the complete `atlas.json` for mip levels and rendering settings.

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

1. Check `generator.format_version`. The sample reads format `1`. The application version is in `generator.version`.
2. Read `sprites[id].texture_index` and select that element of `textures`. Preview page 1 corresponds to index `0`. The singular `texture` field only describes the first page. Resolve PNG paths relative to the JSON file.
3. The `uv` array contains `[u0, v0, u1, v1]` from top left to bottom right. V increases downwards. Here `u0 = 158 / 1024`, `v0 = 6 / 64`, `u1 = (158 + 140) / 1024` and `v1 = (6 + 33) / 64`. Automatic trimming can change the final page width. Use the exported UVs directly.
4. At UI scale 1, a top-left position of `(40, 20)` gives a bottom-right position of `(40 + 140, 20 + 33) = (180, 53)`. Multiply `logical_width` and `logical_height` by your game's UI scale. These dimensions already account for `render_scale`. The sample rounds fractional dimensions and clamps them to at least one pixel when sizing the offscreen target.

`x, y, width, height` describe a pixel rectangle excluding padding. For fixed-size sprites, `content_*` describes the glyphs inside that rectangle. Use the whole sprite UV rectangle to preserve alignment and margins.

## Upload pages and mipmaps

In the [source](../examples/atlas_dx12.cpp), `loadSprite` and `uploadPage` load only the requested page. In a game, cache textures and shader resource views (SRVs) by page and bind the corresponding SRV when the page changes. Page heights can differ.

1. Use `width`, `height` and `mip_levels` to create a `DXGI_FORMAT_R8G8B8A8_UNORM` 2D texture in `COPY_DEST` state. Decode every `mips[i].file` as RGBA8. Level 0 is the original page and is the only entry when mipmaps are disabled. The sample uses WIC's `GUID_WICPixelFormat32bppRGBA` to preserve channel order and the exported alpha representation.
2. Call [GetCopyableFootprints](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12device-getcopyablefootprints) for the upload buffer size and each level's `Offset` and `RowPitch`. Copy `width × 4` bytes per row for that level, then advance the destination by `RowPitch`.
3. Use [CopyTextureRegion](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12graphicscommandlist-copytextureregion) to copy each level into the same texture. For a single plane and one array slice, the destination subresource index equals `level`. After all copies, use [ResourceBarrier](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12graphicscommandlist-resourcebarrier) to transition every level to `PIXEL_SHADER_RESOURCE`.
4. Expose all levels in the [SRV](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12device-createshaderresourceview). The sample uses linear filtering, `CLAMP` addressing and `MaxLOD = mip_levels - 1`. Clamping only applies at page edges. If neighboring text bleeds into smaller sprites, increase padding or limit the sampled mip range.

## Shaders and alpha blending

The vertex shader in `compileShader` maps quad corners from `(0, 0)` to `(1, 1)` using `lerp(uv.xy, uv.zw, corner)`. The pixel shader returns the texture sample unchanged. In `makePipeline`, select the [blend state](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/ns-d3d12-d3d12_render_target_blend_desc) using `rendering.alpha_mode`.

| `alpha_mode` | `SrcBlend` | `DestBlend` |
| --- | --- | --- |
| `straight` | `D3D12_BLEND_SRC_ALPHA` | `D3D12_BLEND_INV_SRC_ALPHA` |
| `premultiplied` | `D3D12_BLEND_ONE` | `D3D12_BLEND_INV_SRC_ALPHA` |

Both modes use `SrcBlendAlpha = ONE` and `DestBlendAlpha = INV_SRC_ALPHA` with `ADD` for both operations. Premultiplied RGB already includes alpha. Multiplying again in the decoder or shader darkens edges. This sample uses UNORM values without color space conversion.

## Submission and readback

One direct queue uploads the page, draws and copies the result. After drawing, transition the target from `RENDER_TARGET` to `COPY_SOURCE`. [Signal a fence on the queue](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12commandqueue-signal) and [wait for completion](https://learn.microsoft.com/en-us/windows/win32/api/d3d12/nf-d3d12-id3d12fence-seteventoncompletion) before mapping the readback buffer.

Keep upload memory alive until the copy completes. Preserve textures and descriptors through their last GPU use. The blocking wait is for a single verification run. Repeating it every frame would stall the CPU.

- Wrong label? Check ID case, the bound page and UV order.
- Oversized text? Check that the quad uses logical dimensions.
- Missing PNG? Keep the JSON and all mip PNGs from the same export together.
