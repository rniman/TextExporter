// C++20 / Windows SDK. See docs/dx12-integration.en.md for the build command.
// Render one exported sprite offscreen through D3D12 WARP, then read back RGBA.
#define NOMINMAX
#include <windows.h>
#include <d3d12.h>
#include <d3dcompiler.h>
#include <dxgi1_4.h>
#include <wincodec.h>
#include <wrl/client.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Data.Json.h>
#include <algorithm>
#include <array>
#include <bit>
#include <cmath>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>
#include <stdexcept>
#include <string>
#include <vector>

#pragma comment(lib, "windowsapp.lib")
#pragma comment(lib, "windowscodecs.lib")
#pragma comment(lib, "ole32.lib")
#pragma comment(lib, "d3d12.lib")
#pragma comment(lib, "dxgi.lib")
#pragma comment(lib, "d3dcompiler.lib")

using Microsoft::WRL::ComPtr;
using winrt::check_hresult;
using winrt::Windows::Data::Json::JsonObject;
using Path = std::filesystem::path;
constexpr auto format = DXGI_FORMAT_R8G8B8A8_UNORM;
constexpr UINT maxSide = D3D12_REQ_TEXTURE2D_U_OR_V_DIMENSION;

struct Sprite {
    UINT page, width, height, drawWidth, drawHeight;
    bool premultiplied;
    std::array<float, 4> uv;
    std::vector<Path> mips;
};

void require(bool ok, const char* message) {
    if (!ok) throw std::runtime_error(message);
}

UINT dimension(double n) {
    require(n >= 1 && n <= maxSide && n == std::floor(n), "Invalid texture dimension");
    return static_cast<UINT>(n);
}

UINT drawSize(double n) {
    require(n > 0 && n <= maxSide, "Invalid logical size");
    return std::max(1u, static_cast<UINT>(std::round(n)));
}

Sprite loadSprite(const Path& file, const wchar_t* id) {
    std::ifstream input(file, std::ios::binary);
    require(input.good(), "Could not open atlas.json");
    const std::string utf8(std::istreambuf_iterator<char>{input}, {});
    const auto atlas = JsonObject::Parse(winrt::to_hstring(utf8));
    require(atlas.GetNamedObject(L"generator").GetNamedNumber(L"format_version") == 1,
            "Expected TextExporter format 1");
    const auto sprites = atlas.GetNamedObject(L"sprites");
    require(sprites.HasKey(id), "Unknown sprite ID");
    const auto item = sprites.GetNamedObject(id);
    const auto pages = atlas.GetNamedArray(L"textures");
    const double index = item.GetNamedNumber(L"texture_index");
    require(index >= 0 && index < pages.Size() && index == std::floor(index), "Invalid page index");

    Sprite s{};
    s.page = static_cast<UINT>(index);
    const auto page = pages.GetObjectAt(s.page);
    require(page.GetNamedNumber(L"index") == index && page.GetNamedString(L"format") == L"RGBA8"
            && page.GetNamedString(L"uv_origin") == L"top-left", "Unexpected texture layout");
    s.width = dimension(page.GetNamedNumber(L"width"));
    s.height = dimension(page.GetNamedNumber(L"height"));
    s.drawWidth = drawSize(item.GetNamedNumber(L"logical_width"));
    s.drawHeight = drawSize(item.GetNamedNumber(L"logical_height"));
    const auto rendering = atlas.GetNamedObject(L"rendering");
    const auto mode = rendering.GetNamedString(L"alpha_mode");
    require(mode == L"straight" || mode == L"premultiplied", "Unknown alpha mode");
    s.premultiplied = mode == L"premultiplied";
    const auto uv = item.GetNamedArray(L"uv");
    require(uv.Size() == 4, "Expected four UV coordinates");
    for (UINT i = 0; i < 4; ++i) s.uv[i] = static_cast<float>(uv.GetNumberAt(i));
    for (UINT i : {0u, 1u})
        require(0 <= s.uv[i] && s.uv[i] < s.uv[i + 2] && s.uv[i + 2] <= 1, "Invalid UV range");

    const auto mips = page.GetNamedArray(L"mips");
    const UINT levels = rendering.GetNamedBoolean(L"mipmaps")
        ? std::bit_width(std::max(s.width, s.height)) : 1;
    require(mips.Size() == levels && levels == page.GetNamedNumber(L"mip_levels"), "Invalid mip count");
    const auto stem = L"atlas_" + std::to_wstring(s.page);
    for (UINT i = 0; i < mips.Size(); ++i) {
        const auto mip = mips.GetObjectAt(i);
        const auto name = stem + (i ? L"_mip" + std::to_wstring(i) : L"") + L".png";
        require(mip.GetNamedNumber(L"level") == i && mip.GetNamedString(L"file") == name.c_str() &&
                mip.GetNamedNumber(L"width") == std::max(1u, s.width >> i) &&
                mip.GetNamedNumber(L"height") == std::max(1u, s.height >> i), "Invalid mip entry");
        s.mips.push_back(file.parent_path() / name);
    }
    return s;
}

D3D12_RESOURCE_DESC textureDesc(UINT width, UINT height, UINT16 mips) {
    D3D12_RESOURCE_DESC d{};
    d.Dimension = D3D12_RESOURCE_DIMENSION_TEXTURE2D;
    d.Width = width;
    d.Height = height;
    d.DepthOrArraySize = 1;
    d.MipLevels = mips;
    d.Format = format;
    d.SampleDesc.Count = 1;
    return d;
}

ComPtr<ID3D12Resource> allocate(ID3D12Device* device, const D3D12_RESOURCE_DESC& desc,
                               D3D12_HEAP_TYPE type, D3D12_RESOURCE_STATES state) {
    D3D12_HEAP_PROPERTIES heap{};
    heap.Type = type;
    heap.CreationNodeMask = heap.VisibleNodeMask = 1;
    ComPtr<ID3D12Resource> resource;
    check_hresult(device->CreateCommittedResource(&heap, D3D12_HEAP_FLAG_NONE, &desc,
                                                  state, nullptr, IID_PPV_ARGS(&resource)));
    return resource;
}

ComPtr<ID3D12Resource> buffer(ID3D12Device* device, UINT64 bytes, D3D12_HEAP_TYPE type) {
    D3D12_RESOURCE_DESC d{};
    d.Dimension = D3D12_RESOURCE_DIMENSION_BUFFER;
    d.Width = bytes;
    d.Height = d.SampleDesc.Count = 1;
    d.DepthOrArraySize = d.MipLevels = 1;
    d.Layout = D3D12_TEXTURE_LAYOUT_ROW_MAJOR;
    return allocate(device, d, type, type == D3D12_HEAP_TYPE_UPLOAD
        ? D3D12_RESOURCE_STATE_GENERIC_READ : D3D12_RESOURCE_STATE_COPY_DEST);
}

void transition(ID3D12GraphicsCommandList* cmd, ID3D12Resource* resource,
                D3D12_RESOURCE_STATES before, D3D12_RESOURCE_STATES after) {
    D3D12_RESOURCE_BARRIER barrier{};
    barrier.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION;
    barrier.Transition = {resource, D3D12_RESOURCE_BARRIER_ALL_SUBRESOURCES, before, after};
    cmd->ResourceBarrier(1, &barrier);
}

// Decode raw channels as RGBA, without WIC premultiplication or sRGB conversion.
ComPtr<ID3D12Resource> uploadPage(ID3D12Device* device, ID3D12GraphicsCommandList* cmd,
                                const Sprite& s, ID3D12Resource* page) {
    ComPtr<IWICImagingFactory> wic;
    check_hresult(CoCreateInstance(CLSID_WICImagingFactory, nullptr, CLSCTX_INPROC_SERVER,
                                  IID_PPV_ARGS(&wic)));
    const auto desc = page->GetDesc();
    std::vector<D3D12_PLACED_SUBRESOURCE_FOOTPRINT> layouts(desc.MipLevels);
    UINT64 bytes = 0;
    device->GetCopyableFootprints(&desc, 0, desc.MipLevels, 0, layouts.data(), nullptr, nullptr, &bytes);
    auto upload = buffer(device, bytes, D3D12_HEAP_TYPE_UPLOAD);
    for (UINT i = 0; i < desc.MipLevels; ++i) {
        const auto& layout = layouts[i];
        const auto& fp = layout.Footprint;
        ComPtr<IWICBitmapDecoder> decoder;
        const auto hr = wic->CreateDecoderFromFilename(s.mips[i].c_str(), nullptr, GENERIC_READ,
                                                       WICDecodeMetadataCacheOnLoad, &decoder);
        if (FAILED(hr)) std::wcerr << L"Cannot read " << s.mips[i].filename().c_str() << L"\n";
        check_hresult(hr);
        ComPtr<IWICBitmapFrameDecode> frame;
        check_hresult(decoder->GetFrame(0, &frame));
        UINT w, h;
        check_hresult(frame->GetSize(&w, &h));
        require(w == fp.Width && h == fp.Height, "PNG dimensions differ from atlas.json");
        ComPtr<IWICBitmapSource> rgba;
        check_hresult(WICConvertBitmapSource(GUID_WICPixelFormat32bppRGBA, frame.Get(), &rgba));
        std::vector<BYTE> pixels(w * h * 4);
        check_hresult(rgba->CopyPixels(nullptr, w * 4, static_cast<UINT>(pixels.size()), pixels.data()));

        const D3D12_RANGE noReads{0, 0};
        void* mapped = nullptr;
        check_hresult(upload->Map(0, &noReads, &mapped));
        BYTE* dst = static_cast<BYTE*>(mapped) + layout.Offset;
        for (UINT row = 0; row < h; ++row)
            std::memcpy(dst + row * fp.RowPitch, pixels.data() + row * w * 4, w * 4);
        upload->Unmap(0, nullptr);

        D3D12_TEXTURE_COPY_LOCATION srcLoc{}, dstLoc{};
        srcLoc.pResource = upload.Get();
        srcLoc.Type = D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
        srcLoc.PlacedFootprint = layout;
        dstLoc.pResource = page;
        dstLoc.Type = D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
        dstLoc.SubresourceIndex = i;
        cmd->CopyTextureRegion(&dstLoc, 0, 0, 0, &srcLoc, nullptr);
    }
    transition(cmd, page, D3D12_RESOURCE_STATE_COPY_DEST, D3D12_RESOURCE_STATE_PIXEL_SHADER_RESOURCE);
    return upload; // The caller keeps this alive through queue completion.
}

ComPtr<ID3D12RootSignature> makeRoot(ID3D12Device* device, UINT levels) {
    D3D12_DESCRIPTOR_RANGE range{D3D12_DESCRIPTOR_RANGE_TYPE_SRV, 1, 0, 0, 0};
    D3D12_ROOT_PARAMETER params[2]{};
    params[0].ParameterType = D3D12_ROOT_PARAMETER_TYPE_DESCRIPTOR_TABLE;
    params[0].DescriptorTable = {1, &range};
    params[0].ShaderVisibility = D3D12_SHADER_VISIBILITY_PIXEL;
    params[1].ParameterType = D3D12_ROOT_PARAMETER_TYPE_32BIT_CONSTANTS;
    params[1].Constants = {0, 0, 4};
    params[1].ShaderVisibility = D3D12_SHADER_VISIBILITY_VERTEX;
    D3D12_STATIC_SAMPLER_DESC sampler{};
    sampler.Filter = D3D12_FILTER_MIN_MAG_MIP_LINEAR;
    sampler.AddressU = sampler.AddressV = sampler.AddressW = D3D12_TEXTURE_ADDRESS_MODE_CLAMP;
    sampler.MaxAnisotropy = 1;
    sampler.ComparisonFunc = D3D12_COMPARISON_FUNC_ALWAYS;
    sampler.MaxLOD = static_cast<float>(levels - 1);
    sampler.ShaderVisibility = D3D12_SHADER_VISIBILITY_PIXEL;
    D3D12_ROOT_SIGNATURE_DESC desc{2, params, 1, &sampler, D3D12_ROOT_SIGNATURE_FLAG_NONE};
    ComPtr<ID3DBlob> blob;
    check_hresult(D3D12SerializeRootSignature(&desc, D3D_ROOT_SIGNATURE_VERSION_1, &blob, nullptr));
    ComPtr<ID3D12RootSignature> root;
    check_hresult(device->CreateRootSignature(0, blob->GetBufferPointer(), blob->GetBufferSize(),
                                              IID_PPV_ARGS(&root)));
    return root;
}

ComPtr<ID3DBlob> compileShader(const char* entry, const char* target) {
    // A four-vertex strip covers the target. Use the exported UV rectangle unchanged.
    static constexpr char shader[] = R"(
        cbuffer Sprite : register(b0) { float4 uv; };
        Texture2D page : register(t0);
        SamplerState linearClamp : register(s0);
        struct Vertex { float4 pos : SV_Position; float2 tex : TEXCOORD; };
        Vertex VS(uint id : SV_VertexID) {
            float2 corner = float2(id & 1, id >> 1);
            Vertex v;
            v.pos = float4(corner * float2(2, -2) + float2(-1, 1), 0, 1);
            v.tex = lerp(uv.xy, uv.zw, corner);
            return v;
        }
        float4 PS(Vertex v) : SV_Target { return page.Sample(linearClamp, v.tex); }
    )";
    ComPtr<ID3DBlob> code, errors;
    const auto hr = D3DCompile(shader, sizeof(shader) - 1, nullptr, nullptr, nullptr, entry, target,
                               D3DCOMPILE_ENABLE_STRICTNESS, 0, &code, &errors);
    if (errors) std::cerr << static_cast<const char*>(errors->GetBufferPointer());
    check_hresult(hr);
    return code;
}

ComPtr<ID3D12PipelineState> makePipeline(ID3D12Device* device, ID3D12RootSignature* root,
                                       bool premultiplied) {
    auto vs = compileShader("VS", "vs_5_0");
    auto ps = compileShader("PS", "ps_5_0");
    D3D12_GRAPHICS_PIPELINE_STATE_DESC pso{};
    pso.pRootSignature = root;
    pso.VS = {vs->GetBufferPointer(), vs->GetBufferSize()};
    pso.PS = {ps->GetBufferPointer(), ps->GetBufferSize()};
    pso.RasterizerState.FillMode = D3D12_FILL_MODE_SOLID;
    pso.RasterizerState.CullMode = D3D12_CULL_MODE_NONE;
    pso.RasterizerState.DepthClipEnable = TRUE;
    pso.PrimitiveTopologyType = D3D12_PRIMITIVE_TOPOLOGY_TYPE_TRIANGLE;
    pso.SampleMask = UINT_MAX;
    pso.SampleDesc.Count = pso.NumRenderTargets = 1;
    pso.RTVFormats[0] = format;
    auto& blend = pso.BlendState.RenderTarget[0];
    blend.BlendEnable = TRUE;
    blend.SrcBlend = premultiplied ? D3D12_BLEND_ONE : D3D12_BLEND_SRC_ALPHA;
    blend.DestBlend = D3D12_BLEND_INV_SRC_ALPHA;
    blend.SrcBlendAlpha = D3D12_BLEND_ONE;
    blend.DestBlendAlpha = D3D12_BLEND_INV_SRC_ALPHA;
    blend.BlendOp = blend.BlendOpAlpha = D3D12_BLEND_OP_ADD;
    blend.RenderTargetWriteMask = D3D12_COLOR_WRITE_ENABLE_ALL;
    ComPtr<ID3D12PipelineState> pipeline;
    check_hresult(device->CreateGraphicsPipelineState(&pso, IID_PPV_ARGS(&pipeline)));
    return pipeline;
}

ComPtr<ID3D12DescriptorHeap> makeHeap(ID3D12Device* device, D3D12_DESCRIPTOR_HEAP_TYPE type) {
    D3D12_DESCRIPTOR_HEAP_DESC desc{};
    desc.Type = type;
    desc.NumDescriptors = 1;
    if (type == D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV)
        desc.Flags = D3D12_DESCRIPTOR_HEAP_FLAG_SHADER_VISIBLE;
    ComPtr<ID3D12DescriptorHeap> heap;
    check_hresult(device->CreateDescriptorHeap(&desc, IID_PPV_ARGS(&heap)));
    return heap;
}

void render(const Sprite& s) {
    ComPtr<IDXGIFactory4> factory;
    ComPtr<IDXGIAdapter> adapter;
    ComPtr<ID3D12Device> device;
    check_hresult(CreateDXGIFactory2(0, IID_PPV_ARGS(&factory)));
    check_hresult(factory->EnumWarpAdapter(IID_PPV_ARGS(&adapter)));
    check_hresult(D3D12CreateDevice(adapter.Get(), D3D_FEATURE_LEVEL_11_0, IID_PPV_ARGS(&device)));

    D3D12_COMMAND_QUEUE_DESC queueDesc{};
    queueDesc.Type = D3D12_COMMAND_LIST_TYPE_DIRECT;
    ComPtr<ID3D12CommandQueue> queue;
    ComPtr<ID3D12CommandAllocator> allocator;
    ComPtr<ID3D12GraphicsCommandList> cmd;
    check_hresult(device->CreateCommandQueue(&queueDesc, IID_PPV_ARGS(&queue)));
    check_hresult(device->CreateCommandAllocator(queueDesc.Type, IID_PPV_ARGS(&allocator)));
    check_hresult(device->CreateCommandList(0, queueDesc.Type, allocator.Get(), nullptr, IID_PPV_ARGS(&cmd)));

    const auto levels = static_cast<UINT16>(s.mips.size());
    auto page = allocate(device.Get(), textureDesc(s.width, s.height, levels),
                         D3D12_HEAP_TYPE_DEFAULT, D3D12_RESOURCE_STATE_COPY_DEST);
    auto upload = uploadPage(device.Get(), cmd.Get(), s, page.Get());
    auto heap = makeHeap(device.Get(), D3D12_DESCRIPTOR_HEAP_TYPE_CBV_SRV_UAV);
    // A default SRV exposes the complete mip chain of this typed Texture2D.
    device->CreateShaderResourceView(page.Get(), nullptr, heap->GetCPUDescriptorHandleForHeapStart());

    auto targetDesc = textureDesc(s.drawWidth, s.drawHeight, 1);
    targetDesc.Flags = D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET;
    auto target = allocate(device.Get(), targetDesc, D3D12_HEAP_TYPE_DEFAULT,
                           D3D12_RESOURCE_STATE_RENDER_TARGET);
    auto rtvHeap = makeHeap(device.Get(), D3D12_DESCRIPTOR_HEAP_TYPE_RTV);
    auto rtv = rtvHeap->GetCPUDescriptorHandleForHeapStart();
    device->CreateRenderTargetView(target.Get(), nullptr, rtv);
    const float clear[4]{};
    cmd->ClearRenderTargetView(rtv, clear, 0, nullptr);
    cmd->OMSetRenderTargets(1, &rtv, FALSE, nullptr);
    D3D12_VIEWPORT viewport{0, 0, float(s.drawWidth), float(s.drawHeight), 0, 1};
    D3D12_RECT scissor{0, 0, LONG(s.drawWidth), LONG(s.drawHeight)};
    cmd->RSSetViewports(1, &viewport);
    cmd->RSSetScissorRects(1, &scissor);

    auto root = makeRoot(device.Get(), levels);
    auto pipeline = makePipeline(device.Get(), root.Get(), s.premultiplied);
    cmd->SetPipelineState(pipeline.Get());
    cmd->SetGraphicsRootSignature(root.Get());
    ID3D12DescriptorHeap* heaps[] = {heap.Get()};
    cmd->SetDescriptorHeaps(1, heaps);
    cmd->SetGraphicsRootDescriptorTable(0, heap->GetGPUDescriptorHandleForHeapStart());
    cmd->SetGraphicsRoot32BitConstants(1, 4, s.uv.data(), 0);
    cmd->IASetPrimitiveTopology(D3D_PRIMITIVE_TOPOLOGY_TRIANGLESTRIP);
    cmd->DrawInstanced(4, 1, 0, 0);

    // Read the rendered texture back for a deterministic, windowless smoke test.
    transition(cmd.Get(), target.Get(), D3D12_RESOURCE_STATE_RENDER_TARGET, D3D12_RESOURCE_STATE_COPY_SOURCE);
    D3D12_TEXTURE_COPY_LOCATION dst{}, src{};
    UINT64 bytes = 0;
    device->GetCopyableFootprints(&targetDesc, 0, 1, 0, &dst.PlacedFootprint, nullptr, nullptr, &bytes);
    auto readback = buffer(device.Get(), bytes, D3D12_HEAP_TYPE_READBACK);
    dst.pResource = readback.Get();
    dst.Type = D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT;
    src.pResource = target.Get();
    src.Type = D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX;
    cmd->CopyTextureRegion(&dst, 0, 0, 0, &src, nullptr);
    check_hresult(cmd->Close());

    ComPtr<ID3D12Fence> fence;
    check_hresult(device->CreateFence(0, D3D12_FENCE_FLAG_NONE, IID_PPV_ARGS(&fence)));
    ID3D12CommandList* lists[] = {cmd.Get()};
    queue->ExecuteCommandLists(1, lists);
    check_hresult(queue->Signal(fence.Get(), 1));
    check_hresult(fence->SetEventOnCompletion(1, nullptr)); // One-shot blocking wait.
    check_hresult(device->GetDeviceRemovedReason());

    void* data = nullptr;
    check_hresult(readback->Map(0, nullptr, &data));
    UINT64 sums[4]{};
    for (UINT y = 0; y < s.drawHeight; ++y) {
        const BYTE* row = static_cast<const BYTE*>(data) + y * dst.PlacedFootprint.Footprint.RowPitch;
        for (UINT x = 0; x < s.drawWidth * 4; ++x) sums[x % 4] += row[x];
    }
    const D3D12_RANGE noWrites{0, 0};
    readback->Unmap(0, &noWrites);
    std::cout << "page=" << s.page << " mips=" << levels << " size=" << s.drawWidth << "x"
              << s.drawHeight << " rgba_sum=" << sums[0] << "," << sums[1] << "," << sums[2]
              << "," << sums[3] << "\n";
}

int wmain(int argc, wchar_t* argv[]) {
    if (argc != 3) {
        std::cerr << "Usage: atlas_dx12.exe path\\to\\atlas.json sprite_id\n";
        return 2;
    }
    try {
        winrt::init_apartment();
        render(loadSprite(argv[1], argv[2]));
    } catch (const winrt::hresult_error& error) {
        std::wcerr << L"HRESULT 0x" << std::hex << unsigned(error.code()) << L": "
                   << error.message().c_str() << L"\n";
        return 1;
    } catch (const std::exception& error) {
        std::cerr << error.what() << "\n";
        return 1;
    }
}
