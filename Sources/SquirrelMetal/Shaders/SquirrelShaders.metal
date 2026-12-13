#include <metal_stdlib>
using namespace metal;

struct MinimapInstance {
    float indentNorm;
    float lengthNorm;
    uint  colorPacked;
    uint  flags; // bit 0: search match, bit 1: active cursor line
};

struct MinimapUniforms {
    float2 viewportSize;
    uint   totalBars;
    float  scrollStartNorm;
    float  scrollEndNorm;
    uint   darkMode;
};

struct VertexOut {
    float4 position [[position]];
    float4 color;
    float2 localUV;
};

// Instanced GPU code minimap bar shader (renders up to 60,000 syntax lines in 1 draw call)
vertex VertexOut squirrel_minimap_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    const device MinimapInstance* instances [[buffer(0)]],
    constant MinimapUniforms& u [[buffer(1)]]
) {
    const float2 quad[6] = {
        float2(0.0, 0.0), float2(1.0, 0.0), float2(0.0, 1.0),
        float2(0.0, 1.0), float2(1.0, 0.0), float2(1.0, 1.0)
    };

    MinimapInstance inst = instances[instanceID];
    float2 uv = quad[vertexID];

    float totalRows = max(float(u.totalBars), 40.0);
    float maxVisibleRows = max(u.viewportSize.y / 2.6, 40.0);
    float rowStep = (totalRows > maxVisibleRows)
        ? (u.viewportSize.y / totalRows)
        : 2.5;
    float barHeight = clamp(rowStep * 0.72, 1.0, 2.2);

    float padX = 6.0;
    float usableW = max(u.viewportSize.x - padX * 2.0, 16.0);
    float x0 = padX + inst.indentNorm * (usableW * 0.38);
    float barW = max(inst.lengthNorm * (usableW - (x0 - padX)), 2.0);
    float y0 = 4.0 + float(instanceID) * rowStep;

    // Expand full-width beacon for search matches or active cursor line
    bool isSearchHit = (inst.flags & 1u) != 0u;
    bool isActiveLine = (inst.flags & 2u) != 0u;

    if (isSearchHit || isActiveLine) {
        x0 = 2.0;
        barW = u.viewportSize.x - 4.0;
        barHeight = max(barHeight, 2.6);
    }

    float px = x0 + uv.x * barW;
    float py = y0 + uv.y * barHeight;

    float ndcX = (px / max(u.viewportSize.x, 1.0)) * 2.0 - 1.0;
    float ndcY = 1.0 - (py / max(u.viewportSize.y, 1.0)) * 2.0;

    uint c = inst.colorPacked;
    float4 rgba = float4(
        float(c & 0xFFu) / 255.0,
        float((c >> 8) & 0xFFu) / 255.0,
        float((c >> 16) & 0xFFu) / 255.0,
        float((c >> 24) & 0xFFu) / 255.0
    );

    if (isSearchHit) {
        rgba = float4(1.0, 0.76, 0.12, 0.95);
    } else if (isActiveLine) {
        rgba = (u.darkMode != 0u)
            ? float4(0.32, 0.68, 1.0, 0.90)
            : float4(0.05, 0.45, 0.95, 0.85);
    }

    VertexOut out;
    out.position = float4(ndcX, ndcY, 0.0, 1.0);
    out.color = rgba;
    out.localUV = uv;
    return out;
}

fragment float4 squirrel_minimap_fragment(VertexOut in [[stage_in]]) {
    return in.color;
}

// Viewport lens overlay quad shader
vertex VertexOut squirrel_lens_vertex(
    uint vertexID [[vertex_id]],
    constant MinimapUniforms& u [[buffer(0)]]
) {
    const float2 quad[6] = {
        float2(0.0, 0.0), float2(1.0, 0.0), float2(0.0, 1.0),
        float2(0.0, 1.0), float2(1.0, 0.0), float2(1.0, 1.0)
    };
    float2 uv = quad[vertexID];

    float totalRows = max(float(u.totalBars), 40.0);
    float maxVisibleRows = max(u.viewportSize.y / 2.6, 40.0);
    float contentHeight = (totalRows > maxVisibleRows)
        ? u.viewportSize.y
        : min(u.viewportSize.y, 4.0 + float(u.totalBars) * 2.5);

    float yStart = clamp(u.scrollStartNorm, 0.0, 1.0) * contentHeight;
    float yEnd = max(yStart + 18.0, clamp(u.scrollEndNorm, 0.0, 1.0) * contentHeight);

    float px = uv.x * u.viewportSize.x;
    float py = yStart + uv.y * (yEnd - yStart);

    float ndcX = (px / max(u.viewportSize.x, 1.0)) * 2.0 - 1.0;
    float ndcY = 1.0 - (py / max(u.viewportSize.y, 1.0)) * 2.0;

    VertexOut out;
    out.position = float4(ndcX, ndcY, 0.0, 1.0);
    out.color = (u.darkMode != 0u)
        ? float4(0.45, 0.65, 1.0, 0.15)
        : float4(0.10, 0.42, 0.92, 0.13);
    out.localUV = uv;
    return out;
}

fragment float4 squirrel_lens_fragment(VertexOut in [[stage_in]]) {
    float border = (in.localUV.y < 0.035 || in.localUV.y > 0.965) ? 1.8 : 1.0;
    return float4(in.color.rgb, clamp(in.color.a * border, 0.0, 0.42));
}
